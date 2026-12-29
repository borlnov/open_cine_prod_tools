<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# ocpt_sync_relay

A self-hostable, single-tenant server for Open Cine Prod Tools' offline-first sync
(`docs/adr/0009-offline-first-sync-through-a-domain-blind-relay.md`).

One binary, one port, one SQLite file. It exposes its routes over one bearer token per project —
append a changeset, read changesets since a sequence number, replace the content of one, upload a
snapshot, fetch the latest snapshot, read and keep a history mark, a WebSocket announcing new work,
and the routes for opaque blobs (below) — and it never reads what a changeset carries or learns a
table name: the domain model on top of it can change without ever redeploying this server. If you are
looking for what it does internally rather than how to run it, start at `lib/ocpt_sync_relay.dart`
and `docs/architecture/sync.md` instead; this file is only the self-hoster's guide. For a "day on
set" walkthrough — starting a relay, sharing its enrolment QR, and the evening reconciliation below
— see `docs/on-set-server.md`.

This is not a multi-tenant hosted service. One instance is for one person or one production:
hosting a second person means running a second instance, not adding an account to this one.

## The two secrets

There are exactly two secrets, and **neither is ever typed by a human into the server** — see
`docs/architecture/sync.md` for the full picture this summarises.

| | Enrolment secret | Project token |
| --- | --- | --- |
| Scope | one relay instance | one project |
| Set by | the operator, as an environment variable, once | the client app, when pairing |
| Handed to | the one person that instance is for, once, out of band | each crew member, by QR code |
| Opens | creating *new* projects on that instance | reading and writing that project, entirely |
| If it leaks | someone fills the disk with projects, reads none of the existing ones | that project is fully exposed |

So the operator picks the enrolment secret and sets it as `OCPT_RELAY_ENROLMENT_SECRET` before the
relay ever starts; it is never entered into any prompt or UI the relay itself presents, because it
has none. A project's token is minted by the client app at pairing time and stored in the app's own
secure storage, never on this server beyond a fast hash of it (the token is full-entropy machine
output, not a human password, so there is nothing to defend against a dictionary attack). Rotating
a project token means re-pairing the crew; rotating the enrolment secret costs nothing, since it is
only ever read when a project is created.

## Environment variables

| Variable | Required | Default | Meaning |
| --- | --- | --- | --- |
| `OCPT_RELAY_ENROLMENT_SECRET` | yes | — | The instance enrolment secret above. The relay refuses to start without it. |
| `OCPT_RELAY_PORT` | no | `8080` | The TCP port the relay listens on. |
| `OCPT_RELAY_ADDRESS` | no | `0.0.0.0` | The address the relay binds to. `0.0.0.0` is what makes it reachable from outside its own container; change it only if you know you need to. |
| `OCPT_RELAY_DB_PATH` | no | `relay.sqlite` | The SQLite file the relay's changesets, snapshots and blobs are stored in. The Docker image sets this to `/data/relay.sqlite`, matching the named volume the compose file mounts there. |
| `OCPT_RELAY_MAX_BLOB_BYTES` | no | `20971520` (20 MiB) | The largest blob, in bytes, one upload may carry. A larger upload is refused with `413`. |
| `OCPT_RELAY_BLOB_QUOTA_BYTES` | no | `2147483648` (2 GiB) | How many bytes of blobs one project may hold in all. An upload past it is refused with `507`. |

Generate an enrolment secret with any source of high-entropy randomness, for example:

```sh
openssl rand -hex 32
```

## The changeset log and the snapshot

The relay keeps every changeset it was sent: a device that was away reads what it missed, however
many snapshots were uploaded meanwhile. Of the snapshots it keeps one per project, the one reaching
the furthest (the newer of two reaching as far); an upload stopping short of it is answered as a
success and dropped. Same bearer token as every other route:

| Route | Answers |
| --- | --- |
| `PUT /projects/<id>/changesets/<sequence>` | `{"envelope": …, "replacedDigest": …}`: an envelope replacing the one held there, and the SHA-256 of the payload it was made from; `204`, `404` no such sequence, `409` `changesetMismatch` for another changeset or `changesetContentMismatch` for a content replaced since, `400` bad body |
| `GET /projects/<id>/history-mark` | `{"mark": string or null}` |
| `PUT /projects/<id>/history-mark` | `{"mark": string or null}`, 128 characters at most; `204` or `400` |

A replacement keeps the sequence number and the creation date, and neither it nor a mark notifies
anybody. What a replacement or a newer snapshot supersedes is overwritten in the database file at
once; a backup made earlier still holds it.

Updating an older relay needs no migration step: on its next start it keeps the snapshot it was
serving for each project and deletes the others, and it renumbers, once, the changesets the older
numbering had left where no device would read them. The next reconciliation also sends the whole log
again, so that nothing an older one skipped stays behind. Back the database up first, as before any
update. What it had already pruned from a log is gone.

## Blobs

Besides the changeset log, the relay stores opaque, content-addressed blobs per project, so the app
can share a file (a photo) without carrying it through the log. A blob's id is the lowercase hex
SHA-256 of its bytes; the relay checks it and knows nothing else about the content. Same bearer
token as every other route:

| Route | Answers |
| --- | --- |
| `PUT /projects/<id>/blobs/<blobId>` | raw body; `204` (also when already held), `400` bad id or digest, `413` over the cap, `507` over the quota |
| `GET /projects/<id>/blobs/<blobId>` | the raw bytes, or `404` |
| `HEAD /projects/<id>/blobs/<blobId>` | `200` or `404`, no body |
| `GET /projects/<id>/blobs` | the JSON array of the blob ids the project holds |
| `DELETE /projects/<id>/blobs/<blobId>` | `204`, held or not; `400` bad id |

A delete overwrites the bytes in the database file, gives the room back to the quota and records the
deletion, so that reconciliation carries it to another relay. A blob the relay does not hold is
recorded too, and asking again adds nothing. The same blob may be put again.

Two routes serve that exchange: `GET /projects/<id>/blob-deletions` lists the recorded deletions,
and `POST` to the same path applies some recorded elsewhere, at most 500 in a request of 128 KiB
(`413` past either).

A relay older than blobs answers `404` to all five; the app and the reconciliation below then carry
on without photos. One older than the delete route answers `404` to it alone, and keeps what it was
asked to delete. Nothing needs migrating: the tables are created on the next start.

## Running it

The package root's `Dockerfile` and `docker-compose.yml` are the supported way to run this in
production. From this directory:

```sh
OCPT_RELAY_ENROLMENT_SECRET=<the secret you generated> docker compose up -d
```

This builds the image, starts one relay instance, persists its SQLite file in a named Docker
volume (`relay-data`), and binds the relay to `127.0.0.1:8080` only — nothing but the host itself
can reach it directly. See the `docker-compose.yml` file itself for how a second person on the same
host is a second service, not a second tenant of this one.

To update a relay, get the newer code (`git pull`) and run the same command with `--build` added:
the image is rebuilt and the volume, with everything the relay holds, is kept.

Building the image directly (without compose) has to be done from the **repository root**, not
from this directory, because this package depends on the sibling package `ocpt_sync_protocol`
through a relative `path:` dependency, and both packages have to be inside the build context for
`dart pub get` to resolve it:

```sh
docker build -f packages/ocpt_sync_relay/Dockerfile -t ocpt_sync_relay .
```

The `docker-compose.yml` file already points its own `context`/`dockerfile` there, so `docker
compose up` from this directory needs no extra flag.

Running the compiled binary directly, with no container at all, works the same way once the two
sibling packages are on disk together — set the environment variables above and run
`dart run bin/ocpt_sync_relay.dart` from this package's own directory, or run the binary
`dart compile exe` produces. `SIGINT`/`SIGTERM` shut it down cleanly (closing the listening socket
and the SQLite database); `SIGTERM` is not delivered on Windows, so only `SIGINT` (Ctrl+C) applies
there.

## Reconciling a set relay upstream

A relay run on set gathers a day's changesets offline; at the end of the day it can reconcile that
log against an upstream relay (typically the production's own prep relay), pushing what it gathered
and pulling what it missed — idempotent, so running it more than once never duplicates anything:

```sh
dart run bin/ocpt_sync_relay.dart reconcile --invite '<ocpt://join…>'
```

`<ocpt://join…>` is the upstream relay's own invite link for the project (the same one a crew
member's own joining screen would use); `--upstream/--project/--token` accepts the same three values
given directly instead. It prints `pushed N, pulled M`, then the blobs it copied the same way (or
that the upstream relay does not carry blobs yet), and exits. Blobs are reconciled too: what either
side deleted is first deleted on the other (an upstream that cannot delete is reported and keeps
it), then each side's missing ones are copied to the other. See `docs/on-set-server.md` for
the full "day on set" runbook this subcommand is one half of — the app's own "Héberger sur ce poste"
panel offers the same reconciliation in place, for whoever has the app open rather than a terminal.

## TLS and the reverse proxy

This server speaks plain HTTP and WebSocket, with no TLS of its own — it is meant to sit behind a
TLS-terminating reverse proxy (Caddy, nginx, Traefik, or similar), which is deliberately not
bundled here: a self-hoster who already runs one for other services should not be made to run a
second. Whatever fronts this relay is what keeps a bearer token off the wire; point it at the
address/port above and it takes care of the rest.

The proxy must let request bodies as large as one blob through, 20 MiB by default (or whatever
`OCPT_RELAY_MAX_BLOB_BYTES` says), or larger files are refused before they reach the relay. nginx,
for one, stops at 1 MiB unless told otherwise (`client_max_body_size 20m;`).

## License

Licensed under the Apache-2.0 license, like the rest of Open Cine Prod Tools. See the repository's
[LICENSES](../../LICENSES/) directory for the full license text.
