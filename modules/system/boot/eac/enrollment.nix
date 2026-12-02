{
  pkgs,
  packages,
}: let
  script = pkgs.writeText "prepare-secureboot-enrollment.py" ''
    import argparse
    import hashlib
    import json
    import os
    import pathlib
    import struct
    import subprocess
    import uuid

    parser = argparse.ArgumentParser(description="Prepare and inventory a de-duplicated public enrollment set; never write EFI variables")
    parser.add_argument("--pki", type=pathlib.Path, required=True)
    parser.add_argument("--factory-variables", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if os.geteuid() != 0:
        parser.error("run as root to protect the PKI and staged administrative artifacts")
    if args.out.exists():
        parser.error("output directory must not already exist")
    os.umask(0o077)
    owner = uuid.UUID((args.pki / "GUID").read_text().strip()).bytes_le
    x509_type = uuid.UUID("a5c059a1-94e4-4aa7-87b5-ab155c2bf072").bytes_le

    def read_factory(name):
        files = list(args.factory_variables.glob(name + "-*"))
        if len(files) != 1:
            parser.error(f"expected exactly one saved {name} EFI variable, found {len(files)}")
        data = files[0].read_bytes()[4:]
        entries = []
        offset = 0
        while offset < len(data):
            if len(data) - offset < 28:
                raise ValueError(f"truncated {name} EFI signature list")
            kind = data[offset:offset+16]
            size, header, entry = struct.unpack_from("<III", data, offset + 16)
            if size < 28 + header or entry <= 16 or offset + size > len(data) or (size - 28 - header) % entry:
                raise ValueError(f"invalid {name} EFI signature list")
            for pos in range(offset + 28 + header, offset + size, entry):
                entries.append((kind, data[pos:pos+16], data[pos+16:pos+entry]))
            offset += size
        if not entries:
            raise ValueError(f"empty factory {name}")
        return entries

    def own_certificate(name):
        certificate = args.pki / "keys" / name / (name + ".pem")
        der = subprocess.check_output(["${pkgs.openssl}/bin/openssl", "x509", "-in", str(certificate), "-outform", "DER"])
        return (x509_type, owner, der)

    ca = pathlib.Path("${packages.certificates}/share/cachyos-eac/cachyos-eac-ca.der").read_bytes()
    if hashlib.sha256(ca).hexdigest() != "2decb6430e3ad1221a4e6fd32000297f13be51dc76ab76f41f26fe44c5e836ad":
        raise ValueError("unexpected CachyOS CA")
    databases = {
        "PK": [own_certificate("PK")],
        "KEK": read_factory("KEKDefault") + [own_certificate("KEK")],
        "db": read_factory("dbDefault") + [own_certificate("db"), (x509_type, owner, ca)],
    }
    args.out.mkdir(parents=True, mode=0o700)
    inventory = {}
    for name, entries in databases.items():
        seen = set()
        encoded = bytearray()
        inventory[name] = []
        for kind, entry_owner, value in entries:
            identity = (kind, value)
            if identity in seen:
                continue
            seen.add(identity)
            # Keep each original owner; owner GUIDs are metadata, not trust identities.
            size = 16 + len(value)
            encoded.extend(kind + struct.pack("<III", 28 + size, 0, size) + entry_owner + value)
            item = {"type": str(uuid.UUID(bytes_le=kind)), "sha256": hashlib.sha256(value).hexdigest()}
            if kind == x509_type:
                item["subject"] = subprocess.check_output(["${pkgs.openssl}/bin/openssl", "x509", "-inform", "DER", "-noout", "-subject"], input=value).decode().strip()
            inventory[name].append(item)
        (args.out / (name + ".esl")).write_bytes(encoded)
    (args.out / "inventory.json").write_text(json.dumps(inventory, indent=2) + "\n")
    hashes = []
    for name in ("PK.esl", "KEK.esl", "db.esl", "inventory.json"):
        hashes.append(hashlib.sha256((args.out / name).read_bytes()).hexdigest() + "  " + name)
    (args.out / "SHA256SUMS").write_text("\n".join(hashes) + "\n")
    print(json.dumps(inventory, indent=2))
    print("Prepared public signature lists only. dbx, EFI variables, keys, boot files and TPM were not changed.")
  '';
in
  pkgs.writeShellScriptBin "eac-prepare-enrollment" ''
    exec ${pkgs.python3}/bin/python3 ${script} "$@"
  ''
