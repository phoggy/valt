---
layout: default
title: Is valt safe?
nav_order: 3
has_children: true
has_toc: false
---

# Is valt safe to use?

valt handles your most valuable secrets: a private key and its passphrase and, if you back up Bitwarden, your whole vault.
You should be wary of any program that does. This page says what valt can see, what it does with it, what you have to
trust, and how to check for yourself.

## Your Bitwarden password

**valt does not ask for it.** To back up a vault, valt runs [`bw`](https://bitwarden.com/help/cli/), Bitwarden's own
command line program, and `bw` asks for your master password. What valt gets back is a session key, which it uses for
the backup and drops when it logs out at the end. (There is one exception, for testing: valt passes on a password that
you put in `VALT_BITWARDEN_DEV_PASSWORD` yourself. Don't use that with a real account.)

**You can also unlock the vault before valt runs:**

```bash
bw login                                 # if you aren't logged in already
export BW_SESSION="$(bw unlock --raw)"   # bw asks for your password
VALT_BITWARDEN_USE_PARENT_SESSION=1 valt backup bitwarden
bw lock; unset BW_SESSION
```

valt then says that it is skipping the login, and leaves you logged in. If `bw` asks for your password anyway, the
session wasn't valid: press ctrl-c and unlock it again.

**But valt does see your vault.** A backup has to read everything in it. Protecting the password protects your account;
it doesn't hide the vault from the program that backs it up. If you don't trust valt with the contents, don't use it for
this.

## What valt sees, and where it goes

| What | What valt does with it |
|---|---|
| Your key's passphrase | Asks for it, uses it to open your private key, and never stores it. |
| Your private key | Stored only encrypted with your passphrase, on your computer and in the paper key you print. While valt signs, the signing key is decrypted only in memory. While it makes a new key, the signing key is in temporary storage in memory; if there is none, on disk, with a warning. |
| Your vault, during a backup | Exported to temporary storage in memory, encrypted to your key, then removed. If no such storage is available, valt asks before using the disk. |
| Backups and encrypted files | Written where you choose. valt uploads nothing: where copies go is up to you. |
| Your name and contacts, for the paper key | Kept in a file on your computer, and printed on your paper key. |

On a Mac, valt makes that storage in memory each time it needs it, which rarely fails. To have it always ready instead, if
you installed valt with Homebrew, run `rayvn-tmp install` once: see [the README](https://github.com/phoggy/valt#optional-ram-backed-temp-storage).

There is no valt account or server, and valt has no telemetry. (Homebrew, if you install with it, has its own analytics,
which you can turn off.)

## What valt changes

- **A backup only reads your vault.** A restore goes only into an empty vault, and is refused otherwise.
- **It logs `bw` out,** before it starts and when it is done, and sets the server `bw` uses. If you use `bw` yourself, log
  in again afterwards, or unlock the vault first, as above.
- **The 2FAS source deletes the export from your downloads directory** once it has encrypted it into `~/valt-sources`.

## When valt uses the network

- **Checking a password or passphrase against known breaches:** sends the first 5 characters of its SHA-1 hash to
  [Have I Been Pwned](https://haveibeenpwned.com/API/v3#PwnedPasswords), never the password or its whole hash. valt does this for each new key passphrase too. Offline, it says that it
  couldn't check, and goes on.
- **Backing up Bitwarden:** `bw` talks to your Bitwarden server. valt also asks GitHub when your version of `bw` was
  released, and Homebrew, if you use it, whether there is a newer one.
- **Installing something, or recovering with Nix:** Homebrew or Nix downloads it, when you run or agree to that.

Everything else works offline: encrypting and decrypting files, and making, checking and extracting archives.

## What you have to trust

- **valt and [rayvn](https://github.com/phoggy/rayvn),** the library it is built on: about 35,000 lines of bash, all
  readable, as installed as well as on GitHub.
- **The tools that do the cryptography:** [age](https://age-encryption.org) encrypts and
  [minisign](https://jedisct1.github.io/minisign/) signs. valt invents no cryptography of its own.
- **The other programs it runs,** such as [mrld](https://github.com/phoggy/mrld), by the same author, which rates each
  new passphrase, and `jq`, `curl`, `xz`, `typst`, `qrtool`, `qpdf`, `exiftool` and `phraze`.
- **Bitwarden's `bw`,** if you back up a vault, and Homebrew or Nix, which install all of this.
- **Any backup source you add from another project.** It runs inside valt, so install only those you trust.
- **Your computer.** valt can't protect you from malware on it, or from someone who has both your key and its passphrase.

## Who makes it, and how

valt and rayvn are designed and maintained by [phoggy](https://github.com/phoggy), a software engineer and architect with
decades of experience, much of it at well-known Silicon Valley companies. I have had to deal with identity fraud once
already, so I prefer to stay anonymous. That means you can't check my experience, and you shouldn't have to rely on it:
everything that matters here can be read and checked.

The core design is mine: secure archives, paper keys, building on age and minisign rather than inventing cryptography, and
the Bitwarden backups, which began as a separate project, wardn. So are most of the strong opinions in valt and rayvn, and
much of the foundation they are built on. I am responsible for what is released.

Since January 2026, much of the code has been written with Claude, an AI model from Anthropic, under my direction. Since
late February 2026, commits made with it name it as co-author. Claude has also reviewed the code in detail, twice: see
[what the reviews found](/valt/safety/reviews/). That finds real bugs, but it is not independent.

**Nobody independent has audited valt yet.** If you'd like to, please do, and
[report what you find](https://github.com/phoggy/valt/blob/main/SECURITY.md).

## Check it yourself

- **Try it with nothing at stake:** see [Try valt without risk](/valt/safety/try/).
- **Have an AI review it for you,** as below.
- **Read the part that logs in to Bitwarden:** `_vaultUnlock` in
  [`lib/bitwarden.sh`](https://github.com/phoggy/valt/blob/main/lib/bitwarden.sh) is about 20 lines.
- **Watch its connections** with a tool such as Little Snitch or LuLu on macOS, or OpenSnitch on Linux.
- **Open a backup without valt.** Each one has a README with the commands, using only `age`, `minisign` and `tar`. You
  never depend on valt to get your data back.
- **Check who made a release:** its tag is
  [signed](https://github.com/phoggy/valt/blob/main/SECURITY.md#checking-who-made-a-release).

## Ask an AI to review it

If you are careful about what you install, have an AI coding tool read valt before you trust it with anything. Use one you
choose, preferably not only Claude, which helped to write it. Get the code of the release you would install, not of `main`,
which changes. valt runs on rayvn, so get both:

```bash
git clone --branch v0.11.0 https://github.com/phoggy/valt
git clone --branch v0.13.0 https://github.com/phoggy/rayvn
```

Open the directory that holds both in the tool, and give it this:

```
Review the security of valt, in valt/, a bash program that encrypts files and backs up Bitwarden vaults. It runs on
the rayvn library, in rayvn/. I am deciding whether to trust it with my secrets. Read the code itself: don't rely on
its comments, documentation or published reviews. Only read. Don't run valt, and don't look at my keys, passwords or
other files.

Answer each question, giving the file and line that shows it:
1. Which secrets can valt see (passphrases, private keys, vault contents, session keys), and where does each go? Is any
   written to disk unencrypted, logged, put in a command's arguments, or left behind if valt fails or is interrupted?
2. What connects to the network, to where, and what is sent?
3. Which files does it change or delete, and could that lose data?
4. Does it run or load any code that is downloaded, hidden, encoded or built from its input?
5. Can a file, archive or backup made by someone else make it run commands, write outside the chosen directory, or
   pass as signed when it isn't?
6. Does it use age and minisign correctly, and check for their failure?

Then list the problems you found, the most serious first, each with a realistic way it could happen. Say which you are
sure of, which you are not, and what you did not read.
```

**An AI can miss real problems, and report ones that aren't real.** A clean answer is not proof. Check anything serious
against the line it names, and if it holds up, please report it privately, as below.

## Reporting a problem

Report anything that could expose people's secrets [privately](https://github.com/phoggy/valt/security), not in a public
issue. Never send your key, passphrase, vault or a real backup.
