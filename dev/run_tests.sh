#!/bin/sh
# Runs every harness test against the addon. Usage: sh dev/run_tests.sh (from the addon folder).
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in dev/harness/*.lua; do
  t=$(basename "$f" .lua)
  case $t in stub|run|run2) continue ;; esac
  out=$(lua "$f" "$PWD" 2>&1)
  if echo "$out" | grep -qE "^lua:|LOAD FAIL|^ERRORS[0-9]*[[:space:]]+[1-9]"; then
    echo "FAIL $t"; echo "$out" | grep -E "^lua:|LOAD FAIL|ERR|^FAIL" | head -5; fail=1
  else
    echo "ok   $t"
  fi
done
for f in dev/datagen/test_*.py; do
  [ -f "$f" ] || continue
  if python3 "$f" >/dev/null 2>&1; then echo "ok   $(basename "$f")"; else echo "FAIL $(basename "$f")"; fail=1; fi
done
exit $fail
