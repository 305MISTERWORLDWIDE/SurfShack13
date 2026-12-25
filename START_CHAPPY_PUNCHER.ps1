param(
    [string]$DreamDaemonPath,
    [switch]$SmokeTest
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Set-Location -LiteralPath $root
$gamePort = 1337
$dbPort = 1338
$dbName = 'chappylocal'
$dbUser = 'chappy_local'
$dbRoot = Join-Path $root 'local-database'
$dbData = Join-Path $dbRoot 'data'
$credsFile = Join-Path $dbRoot 'credentials.json'
$readyFile = Join-Path $dbRoot 'initialised.txt'
$zip = Join-Path $root 'mariadb-portable.zip'
$expectedHash = 'aad30008fd9ce30c12366edc6414920d8596e69d7db94de50c63642a6e2982c3'

function Test-Port([int]$Port) {
    return [bool](Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue)
}

function Find-DreamDaemon {
    if ($DreamDaemonPath -and (Test-Path -LiteralPath $DreamDaemonPath -PathType Leaf)) {
        return $DreamDaemonPath
    }
    $cmd = Get-Command dreamdaemon.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $paths = @()
    foreach ($base in @(${env:ProgramFiles(x86)}, $env:ProgramFiles, $env:LOCALAPPDATA)) {
        if ($base) { $paths += Join-Path $base 'BYOND\bin\dreamdaemon.exe' }
    }
    foreach ($key in @('HKLM:\SOFTWARE\WOW6432Node\Dantom\BYOND', 'HKLM:\SOFTWARE\Dantom\BYOND', 'HKCU:\SOFTWARE\Dantom\BYOND')) {
        $reg = Get-ItemProperty -Path $key -Name installpath -ErrorAction SilentlyContinue
        if ($reg -and $reg.installpath) { $paths += Join-Path $reg.installpath 'bin\dreamdaemon.exe' }
    }
    foreach ($candidate in $paths) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    throw 'BYOND DreamDaemon was not found. Install BYOND 516.1667, then try again. If installed somewhere unusual, run START_CHAPPY_PUNCHER.ps1 with -DreamDaemonPath pointing to dreamdaemon.exe.'
}

function Invoke-DbSql([string]$User, [string]$Password, [string]$Sql, [string]$Database = '') {
    $args = @('--no-defaults', '--protocol=TCP', '--host=127.0.0.1', "--port=$dbPort", "--user=$User", "--password=$Password", '--batch', '--skip-column-names', '--default-character-set=utf8mb4')
    if ($Database) { $args += "--database=$Database" }
    $Sql | & $script:client @args
    if ($LASTEXITCODE -ne 0) { throw "MariaDB SQL operation failed (exit code $LASTEXITCODE)." }
}

function Wait-Database([string]$Password, $Process) {
    for ($i = 0; $i -lt 60; $i++) {
        $Process.Refresh()
        if ($Process.HasExited) { throw 'The private database stopped. See local-database\server-error.log.' }
        if (Test-Port $dbPort) {
            $args = @('--no-defaults', '--protocol=TCP', '--host=127.0.0.1', "--port=$dbPort", '--user=root', "--password=$Password", '--connect-timeout=2', '--batch', '--skip-column-names', '-e', 'SELECT 1')
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                $result = & $script:client @args 2>$null
                if ($LASTEXITCODE -eq 0 -and $result -eq '1') { return }
            } finally { $ErrorActionPreference = $old }
        }
        Start-Sleep -Seconds 1
    }
    throw 'The private database did not become ready. See local-database\server-error.log.'
}

$databaseProcess = $null
$gameProcess = $null
$databaseReady = $false
$creds = $null
try {
    $dd = Find-DreamDaemon
    # BYOND 515+ ships a real Windows CLI server, dd.exe.
    # Prefer it over GUI DreamDaemon so there is no Start button to click.
    $consoleDd = Join-Path (Split-Path -Parent $dd) 'dd.exe'
    if (Test-Path -LiteralPath $consoleDd -PathType Leaf) { $dd = $consoleDd }
    if ($SmokeTest -and (Split-Path -Leaf $dd) -ne 'dd.exe') { throw 'The BYOND console server dd.exe is missing.' }
    foreach ($file in @('tgstation.dmb', 'tgstation.rsc', 'mariadb-portable.zip', 'SQL\tgstation_schema.sql')) {
        if (!(Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf)) { throw "Missing $file. Extract the ENTIRE playable ZIP, not the source repository." }
    }
    if (Test-Port $gamePort) { throw "Game port $gamePort is already in use. Close any other local DreamDaemon server first." }
    if (Test-Port $dbPort) { throw "Database port $dbPort is already in use. Close the other local test server first. This launcher will not connect to it." }

    $maria = Join-Path $dbRoot 'mariadb-10.11.20-winx64'
    $script:client = Join-Path $maria 'bin\mariadb.exe'
    $installer = Join-Path $maria 'bin\mariadb-install-db.exe'
    $daemon = Join-Path $maria 'bin\mariadbd.exe'
    $admin = Join-Path $maria 'bin\mariadb-admin.exe'
    if (!(Test-Path -LiteralPath $daemon -PathType Leaf)) {
        Write-Host 'Preparing bundled MariaDB (first run only)...'
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant() -ne $expectedHash) { throw 'Bundled MariaDB checksum did not match. Re-download the build.' }
        New-Item -ItemType Directory -Path $dbRoot -Force | Out-Null
        Expand-Archive -LiteralPath $zip -DestinationPath $dbRoot
    }

    $fresh = !(Test-Path -LiteralPath $readyFile)
    if ($fresh) {
        if ((Test-Path -LiteralPath $credsFile) -or (Test-Path -LiteralPath $dbData)) {
            throw 'A previous database setup was incomplete. Check local-database logs; to start fresh, extract the ZIP into a NEW folder. Existing data has not been deleted.'
        }
        $creds = @{ root = [guid]::NewGuid().ToString('N'); game = [guid]::NewGuid().ToString('N') }
        $creds | ConvertTo-Json | Set-Content -LiteralPath $credsFile -Encoding ASCII
        Write-Host 'Creating the private local database...'
        & $installer "--datadir=$dbData" "--password=$($creds.root)" "--port=$dbPort" --silent
        if ($LASTEXITCODE -ne 0) { throw 'MariaDB database initialisation failed.' }
    } else {
        if (!(Test-Path -LiteralPath $credsFile -PathType Leaf)) { throw 'Database credentials are missing; existing saves have not been altered.' }
        $creds = Get-Content -LiteralPath $credsFile -Raw | ConvertFrom-Json
    }
    if ($creds.root -notmatch '^[0-9a-f]{32}$' -or $creds.game -notmatch '^[0-9a-f]{32}$') { throw 'Invalid local database credentials file.' }

    $dbArgs = '--no-defaults --console --bind-address=127.0.0.1 --port={0} --basedir="{1}" --datadir="{2}"' -f $dbPort, $maria, $dbData
    $databaseProcess = Start-Process -FilePath $daemon -ArgumentList $dbArgs -WorkingDirectory $maria -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $dbRoot 'server-output.log') -RedirectStandardError (Join-Path $dbRoot 'server-error.log')
    Wait-Database $creds.root $databaseProcess
    $databaseReady = $true

    if ($fresh) {
        Write-Host 'Installing the Surf Shack database schema...'
        # Credentials are generated internally as hex; no player input is used here.
        Invoke-DbSql 'root' $creds.root "CREATE DATABASE chappylocal; CREATE USER 'chappy_local'@'127.0.0.1' IDENTIFIED BY '$($creds.game)'; GRANT SELECT,INSERT,UPDATE,DELETE,EXECUTE ON chappylocal.* TO 'chappy_local'@'127.0.0.1';"
        $OutputEncoding = New-Object System.Text.UTF8Encoding($false)
        $schema = Get-Content -LiteralPath (Join-Path $root 'SQL\tgstation_schema.sql') -Raw -Encoding UTF8
        Invoke-DbSql 'root' $creds.root ($schema + "`r`nINSERT INTO schema_revision (major, minor) VALUES (5, 30);") $dbName
        $version = Invoke-DbSql $dbUser $creds.game 'SELECT major, minor FROM schema_revision ORDER BY date DESC LIMIT 1;' $dbName
        if ($version -notmatch '^5\s+30) { throw 'The expected database schema revision was not installed.' }
        '5.30' | Set-Content -LiteralPath $readyFile -Encoding ASCII
    }

    # Upgrade only the private deployment's old Chappy schema; do not
    # recreate, drop, or reset existing data. The migration is retry-safe.
    if (!$fresh) {
        $version = Invoke-DbSql $dbUser $creds.game 'SELECT major, minor FROM schema_revision ORDER BY date DESC, major DESC, minor DESC LIMIT 1;' $dbName
        if ($version -match '^5\s+29
    @(
        'SQL_ENABLED'
        'ADDRESS 127.0.0.1'
        "PORT $dbPort"
        "FEEDBACK_DATABASE $dbName"
        'FEEDBACK_TABLEPREFIX'
        "FEEDBACK_LOGIN $dbUser"
        "FEEDBACK_PASSWORD $($creds.game)"
    ) | Set-Content -LiteralPath (Join-Path $root 'config\ezdb.txt') -Encoding ASCII

    $initialCount = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
    Write-Host 'Starting the compiled Surf Shack server (no source build required)...'
    $gameArgs = '"{0}" {1} -trusted' -f (Join-Path $root 'tgstation.dmb'), $gamePort
    if ((Split-Path -Leaf $dd) -eq 'dd.exe') { $gameArgs += ' -console -close' }
    if ($SmokeTest) {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru -RedirectStandardOutput (Join-Path $root 'dreamdaemon-output.log') -RedirectStandardError (Join-Path $root 'dreamdaemon-error.log')
    } else {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru
        if ((Split-Path -Leaf $dd) -ne 'dd.exe') { Write-Host 'Click Start in DreamDaemon if prompted, with Security set to Trusted.' }
    }

    $deadline = (Get-Date).AddMinutes(5)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        $gameProcess.Refresh()
        if ($gameProcess.HasExited) { throw 'DreamDaemon exited before the server was ready. See the DreamDaemon window and data\logs.' }
        if (Test-Port $gamePort) {
            $count = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
            if ($count -gt $initialCount) {
                $started = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }
    if (!$started) { throw 'The game did not open its port and create a database round within five minutes. Check the DreamDaemon window and data\logs.' }
    Write-Host 'Server listening and database round created.'
    Write-Host "Join byond://127.0.0.1:$gamePort when world initialisation finishes."
    if ($SmokeTest) { return }
    # Keep the DB alive for the entire lifetime of DreamDaemon.
    $gameProcess.WaitForExit()
} catch {
    Write-Error -ErrorAction Continue $_
    exit 1
} finally {
    if ($gameProcess -and !$gameProcess.HasExited) {
        Stop-Process -Id $gameProcess.Id -ErrorAction SilentlyContinue
        $gameProcess.WaitForExit(10000) | Out-Null
    }
    if ($databaseProcess -and !$databaseProcess.HasExited) {
        if ($databaseReady) {
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                & $admin --no-defaults --protocol=TCP --host=127.0.0.1 "--port=$dbPort" --user=root "--password=$($creds.root)" shutdown 2>$null
            } finally { $ErrorActionPreference = $old }
        }
        if (!$databaseProcess.WaitForExit(15000)) { Stop-Process -Id $databaseProcess.Id -ErrorAction SilentlyContinue }
    }
}
) { throw 'The expected database schema revision was not installed.' }
        '5.29' | Set-Content -LiteralPath $readyFile -Encoding ASCII
    }

    # Use only the dedicated local account for the game; root is never put in game config.
    @(
        'SQL_ENABLED'
        'ADDRESS 127.0.0.1'
        "PORT $dbPort"
        "FEEDBACK_DATABASE $dbName"
        'FEEDBACK_TABLEPREFIX'
        "FEEDBACK_LOGIN $dbUser"
        "FEEDBACK_PASSWORD $($creds.game)"
    ) | Set-Content -LiteralPath (Join-Path $root 'config\ezdb.txt') -Encoding ASCII

    $initialCount = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
    Write-Host 'Starting the compiled Surf Shack server (no source build required)...'
    $gameArgs = '"{0}" {1} -trusted' -f (Join-Path $root 'tgstation.dmb'), $gamePort
    if ((Split-Path -Leaf $dd) -eq 'dd.exe') { $gameArgs += ' -console -close' }
    if ($SmokeTest) {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru -RedirectStandardOutput (Join-Path $root 'dreamdaemon-output.log') -RedirectStandardError (Join-Path $root 'dreamdaemon-error.log')
    } else {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru
        if ((Split-Path -Leaf $dd) -ne 'dd.exe') { Write-Host 'Click Start in DreamDaemon if prompted, with Security set to Trusted.' }
    }

    $deadline = (Get-Date).AddMinutes(5)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        $gameProcess.Refresh()
        if ($gameProcess.HasExited) { throw 'DreamDaemon exited before the server was ready. See the DreamDaemon window and data\logs.' }
        if (Test-Port $gamePort) {
            $count = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
            if ($count -gt $initialCount) {
                $started = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }
    if (!$started) { throw 'The game did not open its port and create a database round within five minutes. Check the DreamDaemon window and data\logs.' }
    Write-Host 'Server listening and database round created.'
    Write-Host "Join byond://127.0.0.1:$gamePort when world initialisation finishes."
    if ($SmokeTest) { return }
    # Keep the DB alive for the entire lifetime of DreamDaemon.
    $gameProcess.WaitForExit()
} catch {
    Write-Error -ErrorAction Continue $_
    exit 1
} finally {
    if ($gameProcess -and !$gameProcess.HasExited) {
        Stop-Process -Id $gameProcess.Id -ErrorAction SilentlyContinue
        $gameProcess.WaitForExit(10000) | Out-Null
    }
    if ($databaseProcess -and !$databaseProcess.HasExited) {
        if ($databaseReady) {
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                & $admin --no-defaults --protocol=TCP --host=127.0.0.1 "--port=$dbPort" --user=root "--password=$($creds.root)" shutdown 2>$null
            } finally { $ErrorActionPreference = $old }
        }
        if (!$databaseProcess.WaitForExit(15000)) { Stop-Process -Id $databaseProcess.Id -ErrorAction SilentlyContinue }
    }
}
) {
            Write-Host 'Upgrading the local Chappy save database to 5.30...'
            Invoke-DbSql 'root' $creds.root 'ALTER TABLE chappy_puncher ADD COLUMN IF NOT EXISTS earned_rank SMALLINT UNSIGNED NOT NULL DEFAULT 0, ADD COLUMN IF NOT EXISTS pending_round_id INT UNSIGNED DEFAULT NULL, ADD INDEX IF NOT EXISTS chappy_pending_round (pending_round_id); UPDATE chappy_puncher SET earned_rank = paid_rank WHERE pending_round_id IS NULL AND earned_rank = 0; INSERT INTO schema_revision (major, minor) VALUES (5, 30);' $dbName
            $version = Invoke-DbSql $dbUser $creds.game 'SELECT major, minor FROM schema_revision ORDER BY date DESC, major DESC, minor DESC LIMIT 1;' $dbName
        }
        if ($version -notmatch '^5\s+30
    @(
        'SQL_ENABLED'
        'ADDRESS 127.0.0.1'
        "PORT $dbPort"
        "FEEDBACK_DATABASE $dbName"
        'FEEDBACK_TABLEPREFIX'
        "FEEDBACK_LOGIN $dbUser"
        "FEEDBACK_PASSWORD $($creds.game)"
    ) | Set-Content -LiteralPath (Join-Path $root 'config\ezdb.txt') -Encoding ASCII

    $initialCount = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
    Write-Host 'Starting the compiled Surf Shack server (no source build required)...'
    $gameArgs = '"{0}" {1} -trusted' -f (Join-Path $root 'tgstation.dmb'), $gamePort
    if ((Split-Path -Leaf $dd) -eq 'dd.exe') { $gameArgs += ' -console -close' }
    if ($SmokeTest) {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru -RedirectStandardOutput (Join-Path $root 'dreamdaemon-output.log') -RedirectStandardError (Join-Path $root 'dreamdaemon-error.log')
    } else {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru
        if ((Split-Path -Leaf $dd) -ne 'dd.exe') { Write-Host 'Click Start in DreamDaemon if prompted, with Security set to Trusted.' }
    }

    $deadline = (Get-Date).AddMinutes(5)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        $gameProcess.Refresh()
        if ($gameProcess.HasExited) { throw 'DreamDaemon exited before the server was ready. See the DreamDaemon window and data\logs.' }
        if (Test-Port $gamePort) {
            $count = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
            if ($count -gt $initialCount) {
                $started = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }
    if (!$started) { throw 'The game did not open its port and create a database round within five minutes. Check the DreamDaemon window and data\logs.' }
    Write-Host 'Server listening and database round created.'
    Write-Host "Join byond://127.0.0.1:$gamePort when world initialisation finishes."
    if ($SmokeTest) { return }
    # Keep the DB alive for the entire lifetime of DreamDaemon.
    $gameProcess.WaitForExit()
} catch {
    Write-Error -ErrorAction Continue $_
    exit 1
} finally {
    if ($gameProcess -and !$gameProcess.HasExited) {
        Stop-Process -Id $gameProcess.Id -ErrorAction SilentlyContinue
        $gameProcess.WaitForExit(10000) | Out-Null
    }
    if ($databaseProcess -and !$databaseProcess.HasExited) {
        if ($databaseReady) {
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                & $admin --no-defaults --protocol=TCP --host=127.0.0.1 "--port=$dbPort" --user=root "--password=$($creds.root)" shutdown 2>$null
            } finally { $ErrorActionPreference = $old }
        }
        if (!$databaseProcess.WaitForExit(15000)) { Stop-Process -Id $databaseProcess.Id -ErrorAction SilentlyContinue }
    }
}
) { throw 'The expected database schema revision was not installed.' }
        '5.29' | Set-Content -LiteralPath $readyFile -Encoding ASCII
    }

    # Use only the dedicated local account for the game; root is never put in game config.
    @(
        'SQL_ENABLED'
        'ADDRESS 127.0.0.1'
        "PORT $dbPort"
        "FEEDBACK_DATABASE $dbName"
        'FEEDBACK_TABLEPREFIX'
        "FEEDBACK_LOGIN $dbUser"
        "FEEDBACK_PASSWORD $($creds.game)"
    ) | Set-Content -LiteralPath (Join-Path $root 'config\ezdb.txt') -Encoding ASCII

    $initialCount = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
    Write-Host 'Starting the compiled Surf Shack server (no source build required)...'
    $gameArgs = '"{0}" {1} -trusted' -f (Join-Path $root 'tgstation.dmb'), $gamePort
    if ((Split-Path -Leaf $dd) -eq 'dd.exe') { $gameArgs += ' -console -close' }
    if ($SmokeTest) {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru -RedirectStandardOutput (Join-Path $root 'dreamdaemon-output.log') -RedirectStandardError (Join-Path $root 'dreamdaemon-error.log')
    } else {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru
        if ((Split-Path -Leaf $dd) -ne 'dd.exe') { Write-Host 'Click Start in DreamDaemon if prompted, with Security set to Trusted.' }
    }

    $deadline = (Get-Date).AddMinutes(5)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        $gameProcess.Refresh()
        if ($gameProcess.HasExited) { throw 'DreamDaemon exited before the server was ready. See the DreamDaemon window and data\logs.' }
        if (Test-Port $gamePort) {
            $count = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
            if ($count -gt $initialCount) {
                $started = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }
    if (!$started) { throw 'The game did not open its port and create a database round within five minutes. Check the DreamDaemon window and data\logs.' }
    Write-Host 'Server listening and database round created.'
    Write-Host "Join byond://127.0.0.1:$gamePort when world initialisation finishes."
    if ($SmokeTest) { return }
    # Keep the DB alive for the entire lifetime of DreamDaemon.
    $gameProcess.WaitForExit()
} catch {
    Write-Error -ErrorAction Continue $_
    exit 1
} finally {
    if ($gameProcess -and !$gameProcess.HasExited) {
        Stop-Process -Id $gameProcess.Id -ErrorAction SilentlyContinue
        $gameProcess.WaitForExit(10000) | Out-Null
    }
    if ($databaseProcess -and !$databaseProcess.HasExited) {
        if ($databaseReady) {
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                & $admin --no-defaults --protocol=TCP --host=127.0.0.1 "--port=$dbPort" --user=root "--password=$($creds.root)" shutdown 2>$null
            } finally { $ErrorActionPreference = $old }
        }
        if (!$databaseProcess.WaitForExit(15000)) { Stop-Process -Id $databaseProcess.Id -ErrorAction SilentlyContinue }
    }
}
) { throw 'Unsupported local database version. Existing data was not reset. Extract into a new folder or consult the SQL/database_changelog.md migration.' }
        '5.30' | Set-Content -LiteralPath $readyFile -Encoding ASCII
    }

    # Use only the dedicated local account for the game; root is never put in game config.
    @(
        'SQL_ENABLED'
        'ADDRESS 127.0.0.1'
        "PORT $dbPort"
        "FEEDBACK_DATABASE $dbName"
        'FEEDBACK_TABLEPREFIX'
        "FEEDBACK_LOGIN $dbUser"
        "FEEDBACK_PASSWORD $($creds.game)"
    ) | Set-Content -LiteralPath (Join-Path $root 'config\ezdb.txt') -Encoding ASCII

    $initialCount = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
    Write-Host 'Starting the compiled Surf Shack server (no source build required)...'
    $gameArgs = '"{0}" {1} -trusted' -f (Join-Path $root 'tgstation.dmb'), $gamePort
    if ((Split-Path -Leaf $dd) -eq 'dd.exe') { $gameArgs += ' -console -close' }
    if ($SmokeTest) {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru -RedirectStandardOutput (Join-Path $root 'dreamdaemon-output.log') -RedirectStandardError (Join-Path $root 'dreamdaemon-error.log')
    } else {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru
        if ((Split-Path -Leaf $dd) -ne 'dd.exe') { Write-Host 'Click Start in DreamDaemon if prompted, with Security set to Trusted.' }
    }

    $deadline = (Get-Date).AddMinutes(5)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        $gameProcess.Refresh()
        if ($gameProcess.HasExited) { throw 'DreamDaemon exited before the server was ready. See the DreamDaemon window and data\logs.' }
        if (Test-Port $gamePort) {
            $count = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
            if ($count -gt $initialCount) {
                $started = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }
    if (!$started) { throw 'The game did not open its port and create a database round within five minutes. Check the DreamDaemon window and data\logs.' }
    Write-Host 'Server listening and database round created.'
    Write-Host "Join byond://127.0.0.1:$gamePort when world initialisation finishes."
    if ($SmokeTest) { return }
    # Keep the DB alive for the entire lifetime of DreamDaemon.
    $gameProcess.WaitForExit()
} catch {
    Write-Error -ErrorAction Continue $_
    exit 1
} finally {
    if ($gameProcess -and !$gameProcess.HasExited) {
        Stop-Process -Id $gameProcess.Id -ErrorAction SilentlyContinue
        $gameProcess.WaitForExit(10000) | Out-Null
    }
    if ($databaseProcess -and !$databaseProcess.HasExited) {
        if ($databaseReady) {
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                & $admin --no-defaults --protocol=TCP --host=127.0.0.1 "--port=$dbPort" --user=root "--password=$($creds.root)" shutdown 2>$null
            } finally { $ErrorActionPreference = $old }
        }
        if (!$databaseProcess.WaitForExit(15000)) { Stop-Process -Id $databaseProcess.Id -ErrorAction SilentlyContinue }
    }
}
) { throw 'The expected database schema revision was not installed.' }
        '5.29' | Set-Content -LiteralPath $readyFile -Encoding ASCII
    }

    # Use only the dedicated local account for the game; root is never put in game config.
    @(
        'SQL_ENABLED'
        'ADDRESS 127.0.0.1'
        "PORT $dbPort"
        "FEEDBACK_DATABASE $dbName"
        'FEEDBACK_TABLEPREFIX'
        "FEEDBACK_LOGIN $dbUser"
        "FEEDBACK_PASSWORD $($creds.game)"
    ) | Set-Content -LiteralPath (Join-Path $root 'config\ezdb.txt') -Encoding ASCII

    $initialCount = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
    Write-Host 'Starting the compiled Surf Shack server (no source build required)...'
    $gameArgs = '"{0}" {1} -trusted' -f (Join-Path $root 'tgstation.dmb'), $gamePort
    if ((Split-Path -Leaf $dd) -eq 'dd.exe') { $gameArgs += ' -console -close' }
    if ($SmokeTest) {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru -RedirectStandardOutput (Join-Path $root 'dreamdaemon-output.log') -RedirectStandardError (Join-Path $root 'dreamdaemon-error.log')
    } else {
        $gameProcess = Start-Process -FilePath $dd -ArgumentList $gameArgs -WorkingDirectory $root -PassThru
        if ((Split-Path -Leaf $dd) -ne 'dd.exe') { Write-Host 'Click Start in DreamDaemon if prompted, with Security set to Trusted.' }
    }

    $deadline = (Get-Date).AddMinutes(5)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        $gameProcess.Refresh()
        if ($gameProcess.HasExited) { throw 'DreamDaemon exited before the server was ready. See the DreamDaemon window and data\logs.' }
        if (Test-Port $gamePort) {
            $count = [int](Invoke-DbSql $dbUser $creds.game 'SELECT COUNT(*) FROM round;' $dbName)
            if ($count -gt $initialCount) {
                $started = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }
    if (!$started) { throw 'The game did not open its port and create a database round within five minutes. Check the DreamDaemon window and data\logs.' }
    Write-Host 'Server listening and database round created.'
    Write-Host "Join byond://127.0.0.1:$gamePort when world initialisation finishes."
    if ($SmokeTest) { return }
    # Keep the DB alive for the entire lifetime of DreamDaemon.
    $gameProcess.WaitForExit()
} catch {
    Write-Error -ErrorAction Continue $_
    exit 1
} finally {
    if ($gameProcess -and !$gameProcess.HasExited) {
        Stop-Process -Id $gameProcess.Id -ErrorAction SilentlyContinue
        $gameProcess.WaitForExit(10000) | Out-Null
    }
    if ($databaseProcess -and !$databaseProcess.HasExited) {
        if ($databaseReady) {
            $old = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                & $admin --no-defaults --protocol=TCP --host=127.0.0.1 "--port=$dbPort" --user=root "--password=$($creds.root)" shutdown 2>$null
            } finally { $ErrorActionPreference = $old }
        }
        if (!$databaseProcess.WaitForExit(15000)) { Stop-Process -Id $databaseProcess.Id -ErrorAction SilentlyContinue }
    }
}
