{
  appimageTools,
  fetchurl,
  jdk25,
  lib,
  runCommandCC,
}: let
  # Backport JDK-8380085 without replacing the bundled JVM or changing JAR order.
  fixedLauncherSource = fetchurl {
    url = "https://raw.githubusercontent.com/openjdk/jdk/4458d9bbad5360ea9c812ce22633c5d971933da4/src/jdk.jpackage/linux/native/applauncher/LinuxLauncher.c";
    hash = "sha256-CpxryirQs5xe2eIVZKhaHoc6ltwuaZ+8UZLZK3xtim0=";
  };

  fixedLauncher = runCommandCC "nuvio-jpackage-launcher" {} ''
    src=${jdk25.src}/src
    linux="$src/jdk.jpackage/linux/native/applauncher"
    shared="$src/jdk.jpackage/share/native/applauncher"
    $CC -O2 -DLINUX \
      -I"$linux" -I"$shared" \
      -I"$src/java.base/share/native/include" \
      -I"$src/java.base/unix/native/include" \
      ${fixedLauncherSource} "$linux/ExecCommand.c" "$linux/LinuxPackage.c" \
      "$shared/JvmLauncherLib.c" -ldl -pthread -o "$out"
  '';
in
  appimageTools.wrapAppImage (finalAttrs: {
    pname = "nuvio";
    version = "0.1.44-beta";

    src = fetchurl {
      url = "https://github.com/NuvioMedia/NuvioDesktop/releases/download/${finalAttrs.version}/Nuvio-Linux-x86_64-${finalAttrs.version}.AppImage";
      hash = "sha256-QtOR8I52oMWPpweKXPr+OeBuDkADDfERFV7roxppCAk=";
    };

    contents = appimageTools.extract {
      inherit (finalAttrs) pname version src;
      # The launcher locates libapplauncher.so relative to /proc/self/exe.
      postExtract = ''
        install -m755 ${fixedLauncher} "$out/bin/Nuvio"
      '';
    };

    passthru.src = finalAttrs.src;

    # The AppImage bundles Java, but uses host libmpv for playback and
    # WebKitGTK/GStreamer for embedded web content.
    extraPkgs = pkgs:
      with pkgs; [
        glib-networking
        gst_all_1.gst-libav
        gst_all_1.gst-plugins-good
        mpv-unwrapped
        webkitgtk_4_1
      ];

    profile = ''
      export GIO_EXTRA_MODULES="/usr/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}"
    '';

    extraInstallCommands = ''
      install -Dm644 ${finalAttrs.contents}/Nuvio.desktop "$out/share/applications/nuvio.desktop"
      substituteInPlace "$out/share/applications/nuvio.desktop" \
        --replace-fail 'Exec=AppRun %u' 'Exec=nuvio %u'
      install -Dm644 ${finalAttrs.contents}/Nuvio.png "$out/share/pixmaps/Nuvio.png"
    '';

    meta = {
      description = "Desktop media player for your own streaming sources";
      homepage = "https://github.com/NuvioMedia/NuvioDesktop";
      license = lib.licenses.gpl3Only;
      mainProgram = "nuvio";
      platforms = ["x86_64-linux"];
    };
  })
