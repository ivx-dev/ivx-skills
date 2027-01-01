#!/bin/sh
# One machine's package, built with the SDK for it, checked and packed:
#   packaging/package.sh SDK-SETUP-SCRIPT SOURCE IVX-HMI BUILD PLUGIN VERSION RPM-ARCH MACHINE NEEDS OUT [MORE...]
# All folders whole paths. SOURCE is the plugin's folder: the repository's top, or a folder in it when the repository holds more than
# one plugin (packaging/ is at the top, and the plugin's plugin.yaml and CMakeLists.txt in SOURCE). Unsigned: the fleet's release key signs it when it is published to the depot. MORE: CMake's arguments for this
# build (-DNAME=VALUE); --check=SCRIPT, each run as SCRIPT STAGE on what is installed before it is packed: one that fails
# stops the package; and --scope=FILE, each list of rights on the vehicle that the plugin's system package lays
# (/etc/ivx/vehicle/NAME.scope; not NAME-set.scope): the package asks for exactly those rights, by the word meta-ivx makes.
set -eu
umask 022   # a folder that a group may write is refused by the car
setup=$1 src=$2 hmi=$3 build=$4 plugin=$5 version=$6 arch=$7 machine=$8 needs=$9
shift 9
out=$1
shift
checks= scopes=
for more; do
    shift
    case $more in
        --check=*) checks="$checks ${more#--check=}" ;;
        --scope=*) scopes="$scopes ${more#--scope=}" ;;
        -D*) set -- "$@" "$more" ;;
        *) echo "not a CMake argument (-D...), --check=SCRIPT or --scope=FILE: $more" >&2; exit 2 ;;
    esac
done
# The emulator (x86_64) logs every process through Theia to a file, as its image does (meta-ivx-emu: IVX_LOG_FILES, IVX_LOG_LIMIT);
# the Pi keeps none. An -DIVX_PLUGIN_LOG... of the caller's wins.
if [ "$machine" = x86_64 ]; then
    said=
    for arg; do case $arg in -DIVX_PLUGIN_LOG=* | -DIVX_PLUGIN_LOG:*=* | -DIVX_PLUGIN_LOG_LIMIT=* | -DIVX_PLUGIN_LOG_LIMIT:*=*) said=1 ;; esac; done
    [ -n "$said" ] || set -- "$@" -DIVX_PLUGIN_LOG=/var/log/ivx "-DIVX_PLUGIN_LOG_LIMIT=;max=1M;keep=4"
fi
top=$(git -C "$src" rev-parse --show-toplevel)
# A plugin with rights on the vehicle is not packed without them by mistake, nor with a list of another plugin's (the recipe's
# folder names it: .../ivx-plugin-NAME/files/...).
found=$(find "$top" -name .git -prune -o -name '*.scope' -print | sed "s|^$top/||" | sort)
if [ -n "$found" ]; then
    echo "lists of rights on the vehicle in the repository: $(echo $found)" >&2
    if [ -z "$scopes" ]; then
        echo "say which the package asks for, with --scope=FILE" >&2
        exit 2
    fi
fi
for scope in $scopes; do
    owner=$(echo "$scope" | sed -n 's|.*/ivx-plugin-\([^/]*\)/.*|\1|p')
    if [ -n "$owner" ] && [ "$owner" != "$plugin" ]; then
        echo "--scope=$scope is a list of the plugin $owner, not of $plugin" >&2
        exit 2
    fi
done
[ -z "$scopes" ] || echo "taken: $(echo $scopes)" >&2
SOURCE_DATE_EPOCH=$(git -C "$top" log -1 --format=%ct)
export SOURCE_DATE_EPOCH
mkdir -p "$build" "$out"
# The SDK from a clean environment: no library path, a short PATH.
in_sdk() { env -i HOME="$HOME" PATH=/usr/bin:/bin LANG=C.UTF-8 SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" sh -euc '. "$0"; "$@"' "$setup" "$@"; }
# No name of a folder of this machine in what is built: a second build elsewhere is the same to the byte.
# Libraries 0755 as in the image: CMake would leave out the execute bit on a Debian or Ubuntu machine alone (/etc/debian_version).
sdk=$(dirname "$setup")
map="-ffile-prefix-map=$build=/build -ffile-prefix-map=$top=/src -ffile-prefix-map=$hmi=/ivx-hmi -ffile-prefix-map=$sdk=/sdk"
in_sdk sh -euc 'm=$1; shift; CFLAGS="${CFLAGS-} $m" CXXFLAGS="${CXXFLAGS-} $m" exec "$@"' sh "$map" cmake -S "$src" -B "$build/b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_SO_NO_EXE=0 -DIVX_HMI="$hmi" "$@"
in_sdk ninja -C "$build/b" -j4
rm -rf "$build/stage"
in_sdk env DESTDIR="$build/stage" cmake --install "$build/b" > /dev/null
for check in $checks; do "$check" "$build/stage" || { echo "$check refused what was built" >&2; exit 1; }; done
# The car gets no debug information (it is 15 of 16 MB); who needs it builds the tag again with the same SDK.
in_sdk sh -euc 'find "$1" -type f | while read -r f; do if readelf -h "$f" > /dev/null 2>&1; then $STRIP --strip-unneeded "$f"; fi; done' sh "$build/stage"
if grep -r -l -a -F -e "$build" -e "$top" -e "$hmi" -e "$sdk" "$build/stage"; then
    echo "a folder of this machine is named in what was built" >&2
    exit 1
fi
# Qt is the target's, nothing looks for its libraries elsewhere, and what was built is for this machine.
grep '^Qt6_DIR:' "$build/b/CMakeCache.txt" | grep -q "/sysroots/$(basename "$setup" | sed 's/^environment-setup-//')/usr/lib/cmake/Qt6$"
# One search path is allowed: a RUNPATH of exactly $ORIGIN, the library's own folder in the plugin's (a view and its items beside it).
if find "$build/stage" -type f -exec sh -c 'readelf -d "$1" 2>/dev/null | sed -n "s/.*(\(RPATH\|RUNPATH\)).*: \[\(.*\)\]\$/\1 \2/p" | grep -q -v -x -F "RUNPATH \$ORIGIN"' sh {} \; -print | grep .; then
    echo "a library search path in what was built other than a RUNPATH of exactly \$ORIGIN" >&2
    exit 1
fi
# Its programs are for this machine (the program may have a name of its own: cabin-management's is cabin_management), and there is one.
programs=0
for f in "$build/stage/usr/libexec/ivx/$plugin"/*; do
    readelf -h "$f" > /dev/null 2>&1 || continue
    readelf -h "$f" | grep -q -i "Machine:.*$(echo "$machine" | tr _ -)" || { echo "$f is not for $machine" >&2; exit 1; }
    programs=$((programs + 1))
done
[ "$programs" -gt 0 ] || { echo "no program in usr/libexec/ivx/$plugin" >&2; exit 1; }
interface=$(cat "$hmi/plugins/INTERFACE")
# What came under `system` in plugin.yaml after the interface had its number, the package asks of the car by name (meta-ivx,
# ivx-plugin-interface.bbclass, says the same): a car that does not know it refuses the package before anything is changed.
keys=$(python3 -c 'import sys, yaml
for key in sorted(set(yaml.safe_load(open(sys.argv[1])).get("system") or {}) - {"services", "folders", "memory_mb"}): print("ivx-plugin-key(system.%s)" % key)' "$src/plugin.yaml")
for key in $keys; do needs="$needs${needs:+ }$key"; done
# The rights it was built with, as one word (meta-ivx, ivx-plugin-interface.bbclass, ivx_plugin_rights): a car with others refuses it.
rights=
if [ -n "$scopes" ]; then
    # shellcheck disable=SC2086
    rights=$(python3 -c 'import hashlib, os, sys
lists = {}
for path in sys.argv[2:]:
    name = os.path.basename(path)
    if name in lists or not name.endswith(".scope") or name.endswith("-set.scope"):
        sys.exit("--scope: %s is not one more list of rights of the system package" % path)
    lists[name] = sorted({word for line in open(path).read().splitlines() for word in line.split("#")[0].split()})
said = "".join("%s\n%s" % (name, "".join(" %s\n" % word for word in words)) for name, words in sorted(lists.items()))
print("ivx-plugin-rights(%s.%s)" % (sys.argv[1], hashlib.sha256(said.encode()).hexdigest()[:16]))' "$plugin" $scopes)
    needs="$needs${needs:+ }$rights"
fi
# A new rpm tree each time: a failed rpmbuild leaves its BUILDROOT, and the next one packed what was left in it.
rm -rf "$build/rpm"
rpmbuild -bb "$top/packaging/plugin.spec" --target "$arch" --define "_topdir $build/rpm" --define "stage $build/stage" \
    --define "plugin $plugin" --define "version $version" --define "interface $interface" ${needs:+--define "needs $needs"}
rpm -qp --requires "$build/rpm/RPMS/$arch"/*.rpm | grep -q -x "ivx-plugin-interface = $interface"
for key in $keys $rights; do rpm -qp --requires "$build/rpm/RPMS/$arch"/*.rpm | grep -q -x -F "$key"; done
# mender-artifact is the SDK's
tool=$(in_sdk sh -c 'command -v mender-artifact')
MENDER_ARTIFACT=$tool python3 -B "$hmi/market/release.py" plugin --machine "$machine" --qt 6.12.0 -o "$out" "$build/rpm/RPMS/$arch"/*.rpm
