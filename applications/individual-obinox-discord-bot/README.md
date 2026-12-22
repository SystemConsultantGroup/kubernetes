# Individual obinox Discord bot

Argo CD deploys Xpenchan into `individual-obinox-discord-bot` on merge to
`main`. For ordinary updates, [one replica with `Recreate`](bot.yaml)
prevents overlapping Pods. It does not stop a bot in another namespace.

## Before merging

- In Vault, set `CLIENT_ID`, `DISCORD_TOKEN` and `GUILD_ID` as strings at
  `kv/applications/individual-obinox-discord-bot/production/bot`. The bot needs
  the [generated Secret](vault.yaml) to start. Keep credentials out of Git and
  rotate any previously exposed token.
- Back up `/data/config.json` externally. The `1Gi` `local-data` volume is
  node-local and unreplicated. Changing namespaces does not migrate data.
- **If retaining settings across a cutover**, coordinate startup before merging:
  stop the old bot, restore its final configuration to the new volume with
  UID/GID 1000 write access, then start the new bot.

## Validation and updates

- **Image:** update the digest in [kustomization.yaml](kustomization.yaml)
  by pull request. Source CI targets `xpenchan-config`, not this repository.
- **Vault:** External Secrets polls every 15 seconds, but a running container
  keeps its old environment. Request a restart through a reviewed Pod-template
  change in Git.
- **Platform review:** render locally from the repository root:

```sh
kubectl kustomize applications/individual-obinox-discord-bot
```
