# `dependabot-cooldown`

Set this on each supported `updates` entry in `.github/dependabot.yml`. Remove shorter SemVer overrides and exclusions that defeat the minimum.

```yaml
cooldown:
  default-days: 7
```

This delays routine version updates, not security updates. Enable security updates; check that package-manager age gates also allow urgent fixes.
