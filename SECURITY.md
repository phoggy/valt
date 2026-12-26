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
