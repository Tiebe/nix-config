{
  appimageTools,
  fetchurl,
  lib,
}:
appimageTools.wrapType2 (finalAttrs: {
  pname = "nuvio";
  version = "0.1.44-beta";

  src = fetchurl {
    url = "https://github.com/NuvioMedia/NuvioDesktop/releases/download/${finalAttrs.version}/Nuvio-Linux-x86_64-${finalAttrs.version}.AppImage";
    hash = "sha256-QtOR8I52oMWPpweKXPr+OeBuDkADDfERFV7roxppCAk=";
  };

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
