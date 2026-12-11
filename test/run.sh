#!/usr/bin/env bash
# Runs bin/compile against a stubbed curl. Usage: test/run.sh
# The stub serves the files named in $STUB_OK (month list) from $STUB_FILE and fails the rest.

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0

mkdir -p "$tmp/stub"
cat >"$tmp/stub/curl" <<'STUB'
#!/usr/bin/env bash
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    --output) out="$2"; shift ;;
    --*) ;;
    http*) url="$1" ;;
  esac
  shift
done
echo "$url" >>"$STUB_LOG"
for m in $STUB_OK; do
  case "$url" in *"-$m.mmdb.gz") cp "$STUB_FILE" "$out"; exit 0 ;; esac
done
exit 22
STUB
chmod +x "$tmp/stub/curl"

printf 'fake-mmdb-%s' "$$" | gzip >"$tmp/good.gz"
head -c 20 "$tmp/good.gz" >"$tmp/truncated.gz"
printf 'fake-mmdb-%s' "$$" >"$tmp/good.mmdb"

this="$(date -u +%Y-%m)"
prev="$(date -u -d "$(date -u +%Y-%m-15) -1 month" +%Y-%m)"

# run <name> <STUB_OK> <STUB_FILE>: fresh build and cache dirs unless the caller pre-seeded them
run() {
  : >"$tmp/log"
  PATH="$tmp/stub:$PATH" STUB_LOG="$tmp/log" STUB_OK="$2" STUB_FILE="$3" \
    "$root/bin/compile" "$tmp/build" "$tmp/cache" "$tmp/env" >"$tmp/out" 2>&1
  rc=$?
}
check() { # <desc> <condition exit status>
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
}
reset() { rm -rf "$tmp/build" "$tmp/cache" "$tmp/env"; mkdir -p "$tmp/build" "$tmp/cache" "$tmp/env"; }
dest="$tmp/build/priv/geo/dbip-city-lite.mmdb"
cached="$tmp/cache/dbip/dbip-city-lite.mmdb"

reset; run current "$this" "$tmp/good.gz"
check "current month: exit 0" "$rc"
cmp -s "$dest" "$tmp/good.mmdb"; check "current month: file written" $?
cmp -s "$cached" "$tmp/good.mmdb"; check "current month: cache written" $?
[ "$(wc -l <"$tmp/log")" -eq 1 ]; check "current month: one download" $?
[ -z "$(find "$tmp/build/priv/geo" "$tmp/cache/dbip" -name '*.tmp.*' -o -name 'work.*')" ]; check "no temp files left" $?

reset; run fallback "$prev" "$tmp/good.gz"
check "previous month fallback: exit 0" "$rc"
cmp -s "$dest" "$tmp/good.mmdb"; check "previous month fallback: file written" $?
grep -q "$prev" "$tmp/log"; check "previous month fallback: asked for it" $?

reset; run truncated "$this $prev" "$tmp/truncated.gz"
check "truncated gzip: exit 0" "$rc"
[ ! -e "$dest" ]; check "truncated gzip: nothing written" $?

reset; mkdir -p "$tmp/cache/dbip"; cp "$tmp/good.mmdb" "$cached"; run cached "" "$tmp/good.gz"
check "download fails, cache present: exit 0" "$rc"
cmp -s "$dest" "$tmp/good.mmdb"; check "download fails, cache present: cache used" $?

reset; mkdir -p "$tmp/cache/dbip" "$tmp/build/priv/geo"; cp "$tmp/good.mmdb" "$cached"
echo old >"$dest"; run keeps "$this" "$tmp/truncated.gz"
cmp -s "$cached" "$tmp/good.mmdb"; check "truncated download never replaces the cache" $?

reset; run nothing "" "$tmp/good.gz"
check "nothing available: exit 0" "$rc"
[ ! -e "$dest" ]; check "nothing available: no file" $?

reset; mkdir -p "$tmp/cache/other"; echo x >"$tmp/cache/other/keep"; run shared "$this" "$tmp/good.gz"
[ -f "$tmp/cache/other/keep" ]; check "other buildpacks' cache untouched" $?

"$root/bin/detect" "$tmp/build" >/dev/null; check "detect: exit 0" $?

if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
