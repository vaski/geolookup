# GeoLookUp

A service for looking up the geolocation of an IPv4 address, IPv6 address, or URL.

## Running the app

```sh
IPSTACK_API_KEY=your-ipstack-key PORT=3007 ACCESS_KEY=YOUR_KEY docker compose up --build --abort-on-container-exit
```

The app needs an IPstack API key. Grab a [free one here](https://ipstack.com/signup/free).

Boot fails fast in `development` and `production` if `IPSTACK_API_KEY` is unset.

`PORT` is optional and defaults to `3000`.

`ACCESS_KEY` is optional. When unset the API is open. When set, every request
must carry `Authorization: Bearer <ACCESS_KEY>`; anything else (missing header,
wrong token, non-Bearer scheme) gets a bare `404 Not Found`.

## API usage examples

The API is mounted under `/api/v1/locations`. Examples below assume the server is running on `localhost:3007`.

### POST - create / cache-fetch

`POST` accepts either an IPv4, IPv6, or URL as `query`. URLs are resolved to an IP at write time; subsequent `GET`/`DELETE` use the resolved IP.

All `POST` requests use the canonical JSON:API body shape:

```json
{ "data": { "type": "locations", "attributes": { "query": "..." } } }
```

IPv4:

```sh
curl -X POST http://localhost:3007/api/v1/locations \
  -H "Content-Type: application/vnd.api+json" \
  -H "Authorization: Bearer YOUR_KEY" \
  -d '{"data": {"type": "locations", "attributes": {"query": "8.8.8.8"}}}'
```

IPv6:

```sh
curl -X POST http://localhost:3007/api/v1/locations \
  -H "Content-Type: application/vnd.api+json" \
  -H "Authorization: Bearer YOUR_KEY" \
  -d '{"data": {"type": "locations", "attributes": {"query": "2001:4860:4860::8888"}}}'
```

URL (resolves to an IP via DNS):

```sh
curl -X POST http://localhost:3007/api/v1/locations \
  -H "Content-Type: application/vnd.api+json" \
  -H "Authorization: Bearer YOUR_KEY" \
  -d '{"data": {"type": "locations", "attributes": {"query": "https://example.com/some/path?foo=bar"}}}'
```

`POST` returns `201 Created` on the first lookup and `200 OK` on subsequent calls for the same IP (cache hit, no upstream call).

### GET - fetch by IP

IPv4:

```sh
curl -H "Authorization: Bearer YOUR_KEY" \
  http://localhost:3007/api/v1/locations/8.8.8.8
```

IPv6 (raw - `curl` handles the colons fine for paths):

```sh
curl -H "Authorization: Bearer YOUR_KEY" \
  'http://localhost:3007/api/v1/locations/2001:4860:4860::8888'
```

IPv6 (URL-encoded - equivalent, resolves to the same record):

```sh
curl -H "Authorization: Bearer YOUR_KEY" \
  http://localhost:3007/api/v1/locations/2001%3A4860%3A4860%3A%3A8888
```

`GET` returns `200 OK` with the resource, or `404 Not Found` if the IP
isn't in the cache. Use `POST` first to populate it.

### DELETE - remove by IP

IPv4:

```sh
curl -X DELETE -H "Authorization: Bearer YOUR_KEY" \
  http://localhost:3007/api/v1/locations/8.8.8.8 -i
```

IPv6:

```sh
curl -X DELETE -H "Authorization: Bearer YOUR_KEY" \
  'http://localhost:3007/api/v1/locations/2001:4860:4860::8888' -i
```

`DELETE` returns `204 No Content` on success, or `404 Not Found` if the
record doesn't exist. The path takes the IP - URLs are write-time
inputs only; resolve via `POST` first, then `DELETE` by the resolved IP.

## Running tests

The test suite runs inside the `web` service against the `db` service from
`docker-compose.yml`. `db:prepare` creates the test database and loads the
schema on first run (and is a no-op after that), so the same command works
from a clean checkout or against an existing database:

```sh
docker compose run --rm -e RAILS_ENV=test web sh -c "bin/rails db:prepare && bundle exec rspec"
```

To run a single file or directory, pass the path to `rspec`:

```sh
docker compose run --rm -e RAILS_ENV=test web sh -c "bin/rails db:prepare && bundle exec rspec spec/lib/geolocation/"
```

## Linting and security

These tools run without the database, so no `db:prepare` or `RAILS_ENV` is
needed. These are the same commands CI runs.

RuboCop (Omakase Ruby style):

```sh
docker compose run --rm web bin/rubocop
```

Pass `-a` (safe autocorrect) or `-A` (all autocorrects, including unsafe) to
fix offenses in place:

```sh
docker compose run --rm web bin/rubocop -a
```

Brakeman (static security analysis):

```sh
docker compose run --rm web bin/brakeman --no-pager
```

bundler-audit (known-vulnerability scan against the gem lockfile). `--update`
refreshes the advisory database before checking; drop it for offline runs:

```sh
docker compose run --rm web bin/bundler-audit check --update
```
