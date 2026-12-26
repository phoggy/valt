---
layout: default
title: Try valt without risk
parent: Is valt safe?
nav_order: 1
permalink: /safety/try/
---

# Try valt without risk

This backs up a made-up Bitwarden vault, erases it and brings it back, without touching your own vault, keys or settings.
You need valt, the Bitwarden CLI (`bw`), and a second email address. For step 5 you also need `age` and `minisign` 2.0 or
later: Homebrew installs them with valt, Nix doesn't, and the ones in Ubuntu 24.04 are too old.

1. **Make a throwaway Bitwarden account** at [vault.bitwarden.com](https://vault.bitwarden.com) with the second address
   and a password you use nowhere else. Add a few made-up logins and a note. (Attachments need a paid plan.)

2. **Use an empty home directory,** so that valt and `bw` don't use your own files and settings. Do everything below in
   this one terminal:

   ```bash
   unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME BITWARDENCLI_APPDATA_DIR BW_SESSION
   realHome="$HOME"; export HOME="$(mktemp -d)"; cd
   ```

3. **Make a throwaway key,** with a new passphrase. You can ignore the advice about a paper key:

   ```bash
   valt setup
   ```

4. **Back up the vault.** `bw`, not valt, asks for the throwaway account's email address and password:

   ```bash
   valt backup bitwarden -o "$HOME"
   ```

5. **Open the backup without valt.** Extract the outer file, and follow the "Extract Manually" steps in its README:

   ```bash
   mkdir look && tar xf backup-*.valt -C look && less look/README.txt
   ```

   You should find your made-up logins in the export.

6. **Erase the vault, then restore it.** On the web site, delete everything in the throwaway vault, folders too, and empty its trash.
   Then:

   ```bash
   valt restore backup-*.valt
   ```

   Look at the vault on the web site: everything should be back.

7. **Clean up.** Close the terminal. The temporary home directory holds
   only throwaway data. Delete the account in its settings on the web site.

If something didn't work, or you had to guess, please [tell us](https://github.com/phoggy/valt/issues).
