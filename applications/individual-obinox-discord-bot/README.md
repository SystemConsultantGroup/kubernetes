# Individual obinox Discord bot

Custom Kustomize deployment of Xpenchan in `individual-obinox-discord-bot`.
Argo CD creates the namespace and its platform labels. `bot.yaml` defines the
Deployment and PVC; `vault.yaml` connects the bot to Vault.

## Before merging

Merging to `main` triggers automatic deployment. On the Vault `kv` mount, set
`CLIENT_ID`, `DISCORD_TOKEN`, and `GUILD_ID` as strings at:

```text
applications/individual-obinox-discord-bot/production/bot
```

The bot requires the generated Secret to start. Keep credentials out of Git and
rotate any previously exposed token.

Configuration persists at `/data/config.json` on a 1 GiB `local-data` PVC.
Storage is node-local and not replicated; keep an external backup. Changing
namespaces does not migrate existing data. If retaining settings, coordinate a
staged cutover before merging: stop the old bot, restore its final configuration
to the new volume with UID/GID 1000 write access, then start the new bot.
One replica with `Recreate` prevents overlapping Pods during ordinary updates.

## Validation and updates

From the repository root:

```sh
kubectl kustomize applications/individual-obinox-discord-bot
```

Follow `AGENTS.md` for repository checks. Update the image digest in
`kustomization.yaml` through Git; existing source CI still updates the old
`xpenchan-config` repository. Vault changes sync every 15 seconds, but running
containers need a new Pod to receive updated environment values. Use a reviewed
Pod-template change in Git when a restart is needed.
