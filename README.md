# GeolookUp

## Running the app

```sh
IPSTACK_API_KEY=your-ipstack-key PORT=3007 docker compose up --build
```

The app needs an ipstack API key. Grab a
[free one here](https://ipstack.com/signup/free).

Boot fails fast in `development` and `production` if `IPSTACK_API_KEY` is unset. `PORT` is
optional and defaults to `3000`.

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
