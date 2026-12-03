let
  yubikey_5c = "age1yubikey1qgjdwvurkzt96kq0ru2wwvpemcpemc2xdldxaas4fv6kf5w5s820ql6mvra";
  yubikey_5 = "age1yubikey1qtz92pnpac4tgeehratk52syxylpwftlujl8ey5curz4h62mam4kyw5jlsd";

  jupiter = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOo3hqDpH8V/FNbLVLhegt9hlbPxMEvMCjUiP8Cr/s4W";
  pluto = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDEvOgR7VedJwRvKO9wD8am7K388emFAgMk31NMzn2di";
  mercury = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOy/tfffA9oA8uP2WSBonNHsaOjwGmQApGUmlYY7M2rg";
  victoria = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINH8VnAkXWIeo7FsDte9mgtBxFvu8N8XG1SYURUYM5Pe";

  tiebe = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMIle0zbHzFaTojB7DJU5LL76pPSSRY5S+tusC/ZNbi2";

  yubikeys = [yubikey_5c yubikey_5];
  hosts = [jupiter pluto mercury victoria];

  all = yubikeys ++ hosts ++ [tiebe];
in {
  "password.age".publicKeys = all;
  "passwordrobbin.age".publicKeys = all;
  "tailscale.age".publicKeys = all;
  "wifi.age".publicKeys = all;
  "atuin.age".publicKeys = all;
  "email/tiebe.tiebe.me.age".publicKeys = all;
  "email/tiebe.tiebe.dev.age".publicKeys = all;
  "email/tiebe.groosman.gmail.com.age".publicKeys = all;

  "avb/password.age".publicKeys = all;
  "avb/ota.key.base64.age".publicKeys = all;
  "avb/avb.key.base64.age".publicKeys = all;
  "avb/ota.cert.base64.age".publicKeys = all;

  "gpg/public.age".publicKeys = all;
  "gpg/private.age".publicKeys = all;
  "gpg/student-public.age".publicKeys = all;
  "gpg/student-private.age".publicKeys = all;
  "github_pk.age".publicKeys = all;

  "ssh/private.age".publicKeys = all;
  "ssh/public.age".publicKeys = all;

  "davfs.age".publicKeys = all;

  "wg-home.age".publicKeys = all;

  "opencode/apipro-key.age".publicKeys = all;
  "opencode/litellm-key.age".publicKeys = all;

  # Firmware administration keys are recovery-only; no host can decrypt them.
  "secure-boot/pk.age".publicKeys = yubikeys;
  "secure-boot/kek.age".publicKeys = yubikeys;
  "secure-boot/db.age".publicKeys = yubikeys ++ [jupiter];
}
