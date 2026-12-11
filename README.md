# gigalixir-buildpack-dbip

A Gigalixir buildpack that fetches the [DB-IP City Lite](https://db-ip.com/db/download/ip-to-city-lite)
database at build time, so an app can look IP addresses up locally.

The database is CC BY 4.0. An app that shows locations from it must credit
["IP Geolocation by DB-IP"](https://db-ip.com).

## What it does

`bin/compile` writes `priv/geo/dbip-city-lite.mmdb` into the app. `mix release` carries `priv/`,
so the file ends up in the release (about 120 MB uncompressed).

- Downloads the current month's `dbip-city-lite-YYYY-MM.mmdb.gz`, and the previous month's if the
  new one is not published yet.
- The download has a timeout. It goes to a temp file, the gzip is verified, and only then is it
  moved into place, so a stalled or truncated download never ships.
- Keeps the decompressed file in `dbip/` under the build cache directory (the second argument to
  `compile`; other buildpacks share that directory, so nothing else is touched). If the download
  fails, the cached copy is used. If there is none either, no file is written.
- Always exits 0: a failed fetch never fails the build. The app must treat a missing file as
  "no location".

## Use

Put it first in the app's `.buildpacks`, pinned to a tag or commit:

```
https://github.com/gigalixir/gigalixir-buildpack-dbip#<ref>
https://github.com/gigalixir/gigalixir-buildpack-elixir
```

Add `priv/geo/` to the app's `.gitignore`, and read the file at runtime (for example with
`Application.app_dir(:my_app, "priv/geo/dbip-city-lite.mmdb")`), not at compile time.

## Test

```
test/run.sh
```

Runs `bin/compile` against a stubbed `curl`: current month, previous-month fallback, truncated
download, cache fallback, and nothing available.
