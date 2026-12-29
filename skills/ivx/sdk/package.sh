#!/bin/sh
# One machine's package, built with the SDK for it, checked and packed: what .github/workflows/release.yml runs for each, and
# the same by hand:
#   packaging/package.sh SDK-SETUP-SCRIPT SOURCE IVX-HMI BUILD PLUGIN VERSION RPM-ARCH MACHINE NEEDS OUT [MORE...]
# All folders whole paths. Unsigned: the listing that a car believes is made and signed apart. MORE: CMake's arguments for this
# build (-DNAME=VALUE), and --check=SCRIPT, each run as SCRIPT STAGE on what is installed before it is packed: one that fails
# stops the package.
set -eu
umask 022   # a folder that a group may write is refused by the car
setup=$1 src=$2 hmi=$3 build=$4 plugin=$5 version=$6 arch=$7 machine=$8 needs=$9
shift 9
out=$1
shift
checks=
for more; do
    shift
    case $more in
        --check=*) checks="$checks ${more#--check=}" ;;
        -D*) set -- "$@" "$more" ;;
        *) echo "not a CMake argument (-D...) or --check=SCRIPT: $more" >&2; exit 2 ;;
    esac
done
SOURCE_DATE_EPOCH=$(git -C "$src" log -1 --format=%ct)
export SOURCE_DATE_EPOCH
mkdir -p "$build" "$out"
# The SDK from a clean environment: no library path, a short PATH.
in_sdk() { env -i HOME="$HOME" PATH=/usr/bin:/bin LANG=C.UTF-8 SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" sh -euc '. "$0"; "$@"' "$setup" "$@"; }
# No name of a folder of this machine in what is built: a second build elsewhere is the same to the byte.
sdk=$(dirname "$setup")
map="-ffile-prefix-map=$build=/build -ffile-prefix-map=$src=/src -ffile-prefix-map=$hmi=/ivx-hmi -ffile-prefix-map=$sdk=/sdk"
in_sdk sh -euc 'm=$1; shift; CFLAGS="${CFLAGS-} $m" CXXFLAGS="${CXXFLAGS-} $m" exec "$@"' sh "$map" cmake -S "$src" -B "$build/b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DIVX_HMI="$hmi" "$@"
in_sdk ninja -C "$build/b" -j4
rm -rf "$build/stage"
in_sdk env DESTDIR="$build/stage" cmake --install "$build/b" > /dev/null
for check in $checks; do "$check" "$build/stage" || { echo "$check refused what was built" >&2; exit 1; }; done
# The car gets no debug information (it is 15 of 16 MB); who needs it builds the tag again with the same SDK.
in_sdk sh -euc 'find "$1" -type f | while read -r f; do if readelf -h "$f" > /dev/null 2>&1; then $STRIP --strip-unneeded "$f"; fi; done' sh "$build/stage"
if grep -r -l -a -F -e "$build" -e "$src" -e "$hmi" -e "$sdk" "$build/stage"; then
    echo "a folder of this machine is named in what was built" >&2
    exit 1
fi
# Qt is the target's, nothing looks for its libraries elsewhere, and what was built is for this machine.
grep '^Qt6_DIR:' "$build/b/CMakeCache.txt" | grep -q "/sysroots/$(basename "$setup" | sed 's/^environment-setup-//')/usr/lib/cmake/Qt6$"
if find "$build/stage" -type f -exec sh -c 'readelf -d "$1" 2>/dev/null | grep -q -E "RPATH|RUNPATH"' sh {} \; -print | grep .; then
    echo "a library search path in what was built" >&2
    exit 1
fi
readelf -h "$build/stage/usr/libexec/ivx/$plugin/$plugin" | grep -q -i "Machine:.*$(echo "$machine" | tr _ -)"
interface=$(cat "$hmi/plugins/INTERFACE")
# What came under `system` in plugin.yaml after the interface had its number, the package asks of the car by name (meta-ivx,
# ivx-plugin-interface.bbclass, says the same): a car that does not know it refuses the package before anything is changed.
keys=$(python3 -c 'import sys, yaml
for key in sorted(set(yaml.safe_load(open(sys.argv[1])).get("system") or {}) - {"services", "folders", "memory_mb"}): print("ivx-plugin-key(system.%s)" % key)' "$src/plugin.yaml")
for key in $keys; do needs="$needs${needs:+ }$key"; done
rpmbuild -bb "$src/packaging/plugin.spec" --target "$arch" --define "_topdir $build/rpm" --define "stage $build/stage" \
    --define "plugin $plugin" --define "version $version" --define "interface $interface" ${needs:+--define "needs $needs"}
rpm -qp --requires "$build/rpm/RPMS/$arch"/*.rpm | grep -q -x "ivx-plugin-interface = $interface"
for key in $keys; do rpm -qp --requires "$build/rpm/RPMS/$arch"/*.rpm | grep -q -x -F "$key"; done
# mender-artifact is the SDK's
tool=$(in_sdk sh -c 'command -v mender-artifact')
MENDER_ARTIFACT=$tool python3 -B "$hmi/market/release.py" plugin --machine "$machine" --qt 6.12.0 -o "$out" "$build/rpm/RPMS/$arch"/*.rpm
