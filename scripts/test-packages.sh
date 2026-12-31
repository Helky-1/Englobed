#!/usr/bin/env bash
set -uo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
cd "$here"

reports="$here/build/test-reports"
mkdir -p "$reports"
summary="$reports/summary.txt"
{
  printf 'commit=%s\n' "$(git rev-parse HEAD)"
  printf 'swift_version=\n'
  swift --version 2>&1
} > "$summary"

status=0
for package in EnglobeDCore YouTubeKit YouTubeMusicKit StremioKit IPTVKit TwitchKit; do
  log="$reports/$package.log"
  printf '\n==> swift test --package-path Packages/%s\n' "$package"
  printf 'command=swift test --package-path Packages/%s\n' "$package" >> "$summary"
  swift test --package-path "Packages/$package" 2>&1 | tee "$log"
  pipeline_status=("${PIPESTATUS[@]}")
  test_status=${pipeline_status[0]}
  tee_status=${pipeline_status[1]}
  if [ "$test_status" -eq 0 ] && [ "$tee_status" -eq 0 ]; then
    result=PASS
  else
    result=FAIL
    status=1
  fi
  printf 'result=%s exit=%s log=build/test-reports/%s.log tee_exit=%s\n' "$result" "$test_status" "$package" "$tee_status" >> "$summary"
done

if [ "$status" -eq 0 ]; then
  printf 'overall=PASS\n' >> "$summary"
else
  printf 'overall=FAIL\n' >> "$summary"
fi
exit "$status"
