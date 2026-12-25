CHAPPY PUNCHER - WINDOWS PLAYABLE TEST BUILD
==========================================

Source: Surf Shack 13 PR #430, commit 7cb5270eefd8c904292d0ede8a18bf740a85630d
BYOND: 516.1667 (or a compatible newer 516 release).
This is a normal game compile, not a CI unit-test executable.

1. Extract ALL files into a new local folder without spaces in its path (e.g. C:\SS13\ChappyPuncher). Do not copy it over a live server.
2. Install BYOND if it is not already installed.
3. Double-click SETUP_LOCAL_DATABASE.cmd once and wait for "Done!".
   This uses the repository's EZDB tool with a separate portable MariaDB database
   in the extracted folder. It needs internet access to download its dependencies.
   The helper configures a random password in config/ezdb.txt and DB port 1338.
4. Double-click START_CHAPPY_PUNCHER.cmd. Wait for world initialization.
5. Connect with BYOND to byond://127.0.0.1:1337 using your normal ckey.
   The default local admin rank is enabled. Leave the hub listing disabled;
   do not forward the game or database ports to the internet.
6. Start a round as a real character with a PDA. Open the PDA's NTNet
   program downloader, Games category, and download Chappy Puncher.
   You must be alive, logged in, carrying an enabled PDA, and playing a
   round as your selected character slot.

Try buying an upgrade, leaving the PDA running, restarting the round,
then returning with the same slot. Test another slot separately.
Prestige after generating 250,000 punches; the local account receives
100 Doubloons per prestige. A local database is mandatory for this feature.
No punches should accrue between rounds or while disconnected.

If the EZDB helper fails or you already have MariaDB installed:
* Create a completely separate LOCAL schema/database and import
  SQL/tgstation_schema.sql. Use a user restricted to that database.
* Set SQL_ENABLED, ADDRESS, PORT, FEEDBACK_DATABASE, FEEDBACK_LOGIN,
  FEEDBACK_PASSWORD and an empty FEEDBACK_TABLEPREFIX in config/dbconfig.txt.
  Ensure config/ezdb.txt does not override these values.
* Open tgstation.dmb manually in DreamDaemon (Trusted, port 1337).
* Check data/logs/ for SQL and runtime errors. Never use live server credentials.

The compiled binaries and runtime files are built from the above PR revision.
For the corresponding source see SOURCE.txt and the repository link.
