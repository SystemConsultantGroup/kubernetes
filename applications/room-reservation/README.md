# Room Reservation

`room-reservation-production` serves the multi-tenant Room Reservation platform
using external MySQL (`115.145.150.240:3306/room_reservation_prod`) and Google
OAuth2.

| Workload | HTTPS hostname |
| --- | --- |
| fe | `semi.room.scg.skku.ac.kr` |
| be | `api.reservation.scg.skku.ac.kr` |

## Adding a tenant domain

The frontend reads `NEXT_PUBLIC_API_URL` at runtime (`next-runtime-env`) and
forwards the request host as `Origin` during SSR; the backend resolves the
tenant from `OriginManagementUnit` in MySQL and handles CORS natively.

To onboard another tenant hostname under `scg.skku.ac.kr`:

1. Register the tenant origin in MySQL (`origin_management_unit`).
1. Authorize `_acme-challenge.<label>` on Bindizr `platform-acme` and record it
   in [platform-acme-grants.yaml](../../argocd/platform/cert-manager/platform-acme-grants.yaml).
1. Convert `fe.http.domain` in [meta.yaml](meta.yaml) to a list containing the
   new hostname and merge.
1. Point the new hostname's DNS A record at the public Gateway once its
   Certificate is `Ready`.

## Backend credentials

Set all five keys in Vault at `kv/applications/room-reservation/production/be`:

- `DB_USERNAME`, `DB_PASSWORD`: MySQL credentials for `room_reservation_prod`.
- `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`: Google OAuth2 client credentials
  matching `GOOGLE_CALLBACK_URI`.
- `JWT_SECRET`: JWT signing secret.
