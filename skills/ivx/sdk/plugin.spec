# One IVX plugin's package, from a staged install (DESTDIR) of a build with the target's SDK, made by rpmbuild on the host:
#
#   SOURCE_DATE_EPOCH=$(git log -1 --format=%ct) rpmbuild -bb plugin.spec --target ARCH --define "_topdir DIR" --define "stage DIR" \
#       --define "plugin NAME" --define "version X.Y.Z" --define "interface N" [--define "needs PACKAGE ..."]
#
# ARCH is the image's own name for the board, which the car's installer checks: corei7_64 (emu), aarch64 (pi4).
# N is plugins/INTERFACE of the ivx-hmi that the plugin was built with. NAME is the plugin's name, as its folders have it
# (weather; web-radio for plugins/web_radio).
# needs: what plugin.yaml's system part needs of the car besides the System UI (ca-certificates for one that reads the internet).
%global debug_package %{nil}
# The host's strip and its other post-install steps do not know a cross-built program: nothing is changed after the build.
%global __os_install_post %{nil}
%global _build_id_links none
# The car's rpm reads zstd.
%global _binary_payload w19.zstdio
# The same sums from a second run: times from SOURCE_DATE_EPOCH (the tagged commit's), no build host.
%global use_source_date_epoch_as_buildtime 1
%global clamp_mtime_to_source_date_epoch 1
%global _buildhost reproducible
Name:      ivx-plugin-%{plugin}
Version:   %{version}
Release:   r0
Summary:   The IVX plugin %{plugin}
License:   Apache-2.0
# The host's dependency finder names the host's packages: what the car has is said here, by the car's own names.
AutoReqProv: no
Provides:  ivx-plugin-%{plugin} = %{version}-r0
Requires:  ivx-system-ui
Requires:  ivx-plugin-interface = %{interface}
Requires:  qtbase >= 6.12.0
%{?needs:Requires:  %{needs}}

%description
The IVX plugin %{plugin}, built against plugin interface %{interface}.

%install
cp -a %{stage}/. %{buildroot}/
# Its own paths only (plugins/plugin.cmake), those that the build made: anything else in the stage stops rpmbuild
# ("Installed (but unpackaged) file(s) found"), as the car's installer would refuse it.
cd %{buildroot}
for p in usr/share/ivx/plugins/%{plugin} usr/libexec/ivx/%{plugin} usr/lib/theia/tree.d/ivx-%{plugin}.json \
         usr/lib/tmpfiles.d/ivx-plugin-%{plugin}.conf; do
    [ ! -e "$p" ] || echo "/$p"
done > %{_builddir}/plugin.files

%files -f %{_builddir}/plugin.files
%defattr(-,root,root,-)
