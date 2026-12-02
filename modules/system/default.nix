{inputs, ...}: {
  imports = [
    ./boot/eac
    ./boot/secure-boot
    ./boot/systemdboot
    ./boot/plymouth
    ./networking/bluetooth
    ./networking/network
    ./networking/tailscale
    ./networking/wifi
    ./sound
    ./sound/deep-filter
    ./sound/arctis-eq
    ./users/tiebe
    ./users/tiebe/email
    ./users/robbin
    ./ddc
    ./boot/darlings
    ./boot/evict-darlings
    ./darlings.nix
  ];
}
