# Inactive RFC2136 DNS example

ExternalDNS does not publish `scg.skku.ac.kr` records. Coordinate changes with
the DNS owner. The Argo CD root excludes the `.example` manifests here;
[alumni DNS-01](../cert-manager/README.md#alumni-dns-01-through-bindizr) is
separate.

Do not activate the example by renaming files alone. A rollout requires an
approved RFC2136 endpoint and TSIG secret, a unique TXT owner ID, narrow domain
filters, an Argo CD Application included in the root Kustomization, and a review
of record ownership alongside the active Cloudflare instance.

Keep credentials out of this directory. Before enabling reconciliation,
document record ownership and operating procedures here. Do not switch from
`upsert-only` to `sync` without authenticated AXFR and a deletion review.
