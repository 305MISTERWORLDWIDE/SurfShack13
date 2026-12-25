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
   byond://127.0.0.1:1337
5. Start a round, use a PDA while alive, open the NTNet program downloader,
   select Games and install Chappy Puncher.

If DreamDaemon is installed outside of the normal BYOND installation path,
run START_CHAPPY_PUNCHER.ps1 with -DreamDaemonPath pointing to dreamdaemon.exe.

The launcher creates a private, loopback-only database on port 1338.
It generates passwords for the local deployment, uses a scoped SQL user for
the game, and never needs live server credentials. No Windows service is installed.
Do not port-forward these local testing ports. Close DreamDaemon normally to
retain progress. The local-database folder contains your test saves and credentials.

If startup fails, copy the error from the launcher window. MariaDB details
are in local-database\server-error.log; game logs are in data\logs.
If you want to reset all local testing progress, extract the same ZIP into a
new folder rather than deleting any existing data.

Source game revision: 7cb5270eefd8c904292d0ede8a18bf740a85630d
Surf Shack 13 PR #430: https://github.com/peppyrmynt/SurfShack13/pull/430
Portable MariaDB 10.11.20: https://mariadb.org/
The bundled MariaDB archive retains its included licence and notices.
