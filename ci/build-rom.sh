#!/usr/bin/env bash
# Run only in the disposable source checkout created by lineage-17.1.yml.
set -eo pipefail
if [[ $GITHUB_ACTIONS != true || $RUNNER_ENVIRONMENT != github-hosted ||
      $(pwd -P) != "$GITHUB_WORKSPACE/lineage" || ! -s .repo/project.list ||
      ! -d .repo || -L .repo || $OUTBOX != "$GITHUB_WORKSPACE/result" ]]; then
    echo "Expected the hosted runner's LineageOS checkout" >&2
    exit 1
fi

unset USE_CCACHE CCACHE_EXEC CCACHE_DIR
export CCACHE_DISABLE=1
source build/envsetup.sh && lunch lineage_eros_p1-userdebug || exit 1

# Roomservice can fetch additional projects during lunch. Pin the final tree
# before dropping Git storage, including the LFS cache for the WebView APK.
cd "$TREE"
[[ $(pwd -P) == "$GITHUB_WORKSPACE/lineage" ]]
repo manifest -r -o "$OUTBOX/manifest.xml"
test -s "$OUTBOX/manifest.xml"
df -h .
while IFS= read -r project; do
    [[ -n $project && $project != /* && /$project/ != */../* ]] || exit 1
    if [[ -L $project/.git || -f $project/.git ]]; then
        unlink "$project/.git"
    fi
done < .repo/project.list
rm -rf -- .repo
# Keep Git version probes from discovering the enclosing workflow repository.
export GIT_CEILING_DIRECTORIES="$GITHUB_WORKSPACE"

report_disk() {
    df -h . | tail -1 | tee -a "$OUTBOX/disk.log"
}
report_disk
while sleep 300; do report_disk; done &
monitor=$!
trap 'kill "$monitor" 2>/dev/null || true; report_disk' EXIT
mka bacon -j4
