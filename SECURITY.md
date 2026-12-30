# Security

## Reporting a security problem

Please report it privately, not in a public issue: open the repo's
[Security tab](https://github.com/phoggy/valt/security) and choose **Report a vulnerability**. Only the maintainer, and
anyone you or they add, can see the report.

Say what you found, which version (`valt --version`), and how to reproduce it. Use made-up data and
throwaway keys: never send a real passphrase, private key, paper key, vault or backup. You will be told
whether it is confirmed, and when a fix is released, and credited in the release's notes if you wish.

## Which versions get fixes

Only the latest release. To upgrade, run `brew upgrade valt` or `nix profile upgrade valt`.

valt's encryption and signing are done by [age](https://age-encryption.org/) and
[minisign](https://jedisct1.github.io/minisign/), and its command-line tools come from
[rayvn](https://github.com/phoggy/rayvn). If you cannot tell where a problem is, report it here.

## Checking who made a release

The tag of every release after 0.10.0 is signed with the maintainer's key, whose fingerprint is:

```
SHA256:ErAkumj15oZ7Fca6uchd7OIM7HN1SWI7o+wO7eCyxQA
```

The ["Is valt safe?"](https://rayvn.ink/valt/safety/#check-it-yourself) page shows it too: the two should match.

**On GitHub:** open the release from the [releases page](https://github.com/phoggy/valt/releases), and click **Verified**. The
key fingerprint shown there should be the one above, without `SHA256:`. This takes GitHub's word for it.

**Yourself, with git:** put the release's version in place of `VERSION`:

```bash
git clone https://github.com/phoggy/valt
cd valt
echo 'phynix@phoggy.me ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMdhqok8jQdMwNgG1iDQMLDddxtH3JIwMYGx7UGgyIit' > ../release-signers
git -c gpg.ssh.allowedSignersFile=../release-signers tag -v vVERSION
```

It should say `Good "git" signature for phynix@phoggy.me`, with that fingerprint.

Both check the release on GitHub, not the copy you installed: Homebrew and Nix do not check this signature when they
install valt.
