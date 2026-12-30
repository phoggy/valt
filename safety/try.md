---
layout: default
title: Try valt without risk
parent: Is valt safe?
nav_order: 1
permalink: /safety/try/
---

# Try valt without risk

This backs up a made-up Bitwarden vault, erases it and brings it back, without touching your own vault, keys or settings.
You need valt, the Bitwarden CLI (`bw`), and a second email address.

1. **Make a throwaway Bitwarden account** at [vault.bitwarden.com](https://vault.bitwarden.com) with the second address
   and a password you use nowhere else. Add a few made-up logins and a note. (Attachments need a paid plan.)

   If you already use Bitwarden or another password manager, save this account's email address and password in your own
   vault: you will need them more than once, and can then copy and paste them.

2. **Open a new terminal window, and give it an empty home directory,** so that valt and `bw` don't use your own files and
   settings. Run everything below in that window, and nothing else:

   ```bash
   unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
   unset BITWARDENCLI_APPDATA_DIR BW_SESSION
   tryHome="$(mktemp -d)" && touch "${tryHome}/.valt-try" && export HOME="${tryHome}" && cd && clear
   ```

3. **Make a throwaway key,** with a new passphrase. You can ignore the advice about a paper key:

   ```bash
   valt setup
   ```

   Save the passphrase with the account's password. A password manager is a good place for a real key's passphrase too, but
   never the only one: if you were locked out of it, you would need the passphrase to open its backup.

   Setup ends by saying how to encrypt a file or make a backup. Go on to step 4, which has the exact command to use here.

4. **Back up the vault.** valt encrypts and signs the backup with the key from step 3, which is now your default key, and
   asks for its passphrase. `bw`, not valt, asks for the throwaway account's email address and password:

   ```bash
   valt backup bitwarden -o "${HOME}"
   ```

   `-o "${HOME}"` puts the backup in the empty home directory, where the next steps look for it. Without it, valt would ask
   where to keep your backups.

   Bitwarden may also ask for a code ("New device verification required"), since the empty home directory makes `bw` look
   like a new device. It emails the code to the throwaway account's address.

   Afterwards, valt warns that the key has no paper key, and asks whether you have backed up the key file. You would want
   both for a real key, but not for this one: ignore the warning, and choose **stop asking**.

5. **Open the backup without valt.** You would normally never do this: valt does it all with one command, as in step 6. It is
   a failsafe, for anyone who has to open a backup and can't install valt, or would rather not. Trying it shows that your
   data never depends on valt: standard tools are enough.

   This step uses `age` and `minisign` directly. Whether you have them depends on how you installed valt:

   - **With Homebrew:** you have them. There is nothing to do.
   - **With Nix:** valt keeps its own copies to itself. Run this to make them available in this window:

     ```bash
     tools="$(nix --extra-experimental-features 'nix-command flakes' build --no-link --print-out-paths github:phoggy/valt/release#tools)"
     export PATH="${tools}/bin:${PATH}"
     ```

   - **Another way:** check that `age --version` says 1.3 or later, and `minisign -v` 2.0 or later. Ubuntu 24.04's packages
     are too old, but both projects have Linux downloads: [age](https://github.com/FiloSottile/age/releases) and
     [minisign](https://github.com/jedisct1/minisign/releases).

   Every backup contains a README that explains how to open it without valt. To see it, unpack the backup's outer layer (of
   the newest one, if you made several) into a new directory:

   ```bash
   cd && mkdir -p look && cd look
   tar xf "$(printf '%s\n' ../backup-*.valt | tail -1)" && cat README.txt
   ```

   Find "Extract Manually" in the README, and run the commands it lists, one at a time. Where a command has `<key>`, put
   the path of your throwaway key instead: `~/.config/valt/NAME.key`, where NAME is your user name on this computer, or
   the name you chose in step 3.

   Then look for your made-up entries in the vault's export. This lists their names:

   ```bash
   grep '"name"' extracted/sources/valt/bitwarden/vault.json
   ```

   To see everything in it, passwords included, use `cat` in place of `grep '"name"'`.

   When you're done, go back to the home directory:

   ```bash
   cd
   ```

6. **Erase the vault, then restore it.** On the web site, first check that you are logged in to the **throwaway** account:
   this cannot be undone! Go to Settings → My account and, in the red "Danger zone" section, click **Purge vault**, then
   enter the account's master password to confirm. Then:

   ```bash
   cd && valt restore "$(printf '%s\n' backup-*.valt | tail -1)"
   ```

   Look at the vault on the web site: everything should be back.

7. **Clean up.** Delete the temporary home directory, which holds the throwaway key, the backup and what you extracted:

   ```bash
   if [[ -n "${tryHome}" && -f "${tryHome}/.valt-try" ]]; then
       cd / && rm -rf -- "${tryHome}" && echo "Deleted ${tryHome}. Now close this window."
   else
       echo "Nothing deleted: it is already gone, or this is not the window from step 2"
   fi
   ```

   It deletes only a directory that step 2 made, which it knows by the empty file `.valt-try` that step 2 puts there.

   Then close that terminal window, since its home directory is gone, and delete the throwaway account in its settings on
   the web site, and its entry in your own vault if you made one. To try again, start from step 1 with a new window.

If something didn't work, or you had to guess, please [tell us](https://github.com/phoggy/valt/issues).
