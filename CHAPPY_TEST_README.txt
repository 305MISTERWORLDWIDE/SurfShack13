CHAPPY PUNCHER - WINDOWS PRECOMPILED PLAYTEST
===========================================

NO BUILDING OR COMPILING IS NECESSARY.

1. Install BYOND 516.1667 if you do not already have it.
2. Extract this complete ZIP into a NEW folder (e.g. C:\SS13\Chappy).
3. Double-click PLAY_CHAPPY_PUNCHER.bat. Keep its window open.
   The compiled game and portable MariaDB are included. The first launch
   extracts MariaDB and creates a private database in the same folder.
   No Python, Node, Git, separate SQL install, or Dream Maker compile is required.
4. Once the DreamDaemon window is ready, join:
   the byond://127.0.0.1:PORT address printed in the launcher.
   (Normally byond://127.0.0.1:1337.)
5. Start a round, use a PDA while alive, and open Chappy Puncher in its main menu.
   The game is preinstalled and uses no PDA storage.
   Training is shared by BYOND ckey; off-station/Lavaland automation is halved
   and automation stops inside lockers. Manual clicks are capped at 10/sec
   and 5,000 per round. Prestige rewards are paid at round end.
   Charge emergency overclock with 100 manual punches, then get +50%
   automation for 30 seconds. Try the Lavaland hunts, industrial retrofits,
   revised drill starting equipment and improved PDA performance.

If DreamDaemon is installed outside of the normal BYOND installation path,
run START_CHAPPY_PUNCHER.ps1 with -DreamDaemonPath pointing to dreamdaemon.exe.

The launcher automatically selects free game and database ports (normally
1337 and 1338), even if a separate local test server is using those ports.
It never connects to someone else's database or stops another server.
Only one server may use the same extracted folder at a time.
The database listens on loopback only.
It generates passwords for the local deployment, uses a scoped SQL user for
the game, and never needs live server credentials. No Windows service is installed.
Do not port-forward these local testing ports. Close DreamDaemon normally to
retain progress. The local-database folder contains your test saves and credentials.

If startup fails, copy the error from the launcher window. MariaDB details
are in local-database\server-error.log; game logs are in data\logs.
If you want to reset all local testing progress, extract the same ZIP into a
new folder rather than deleting any existing data. If upgrading an older
self-contained test build, stop it and back up the local-database folder
before replacing files; the launcher migrates 5.29 and 5.30 saves to 5.31.
The migration keeps the most advanced slot and all unpaid rewards; the old
slot table remains as a backup.

Source game revision: 0adf0f961fad769f898f973c8d7088c16fb39f19
Surf Shack 13 PR #430: https://github.com/peppyrmynt/SurfShack13/pull/430
Portable MariaDB 10.11.20: https://mariadb.org/
The bundled MariaDB archive retains its included licence and notices.
