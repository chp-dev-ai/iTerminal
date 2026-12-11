#!/usr/bin/env python3
"""Run iTerminal's authentication and SFTP smoke test against a disposable loopback SSH server."""

from pathlib import Path
import socket
import subprocess
import tempfile
import time
import os
import pwd

root = Path(__file__).resolve().parents[2]

with tempfile.TemporaryDirectory(prefix="iterminal-smoke-") as temp:
    fixture = Path(temp)
    tool = fixture / "integration"
    subprocess.run(
        ["swiftc", str(root / "Tests/Integration/main.swift"),
         *(str(root / f"Sources/iTerminal/{name}.swift")
           for name in ("Hosts", "LinuxDistribution", "Localization", "SSH", "SFTP")),
         "-o", str(tool)],
        check=True,
    )

    for name, passphrase in (
        ("host_key", ""), ("wrong_host_key", ""), ("user_ca", ""),
        ("client_key", "loopback-passphrase"), ("jump key's file", ""),
    ):
        subprocess.run(
            ["/usr/bin/ssh-keygen", "-q", "-t", "ed25519", "-N", passphrase, "-f", str(fixture / name)],
            check=True,
        )

    username = pwd.getpwuid(os.getuid()).pw_name
    subprocess.run(
        ["/usr/bin/ssh-keygen", "-q", "-s", str(fixture / "user_ca"), "-I", "iterminal-test",
         "-n", username, "-V", "-1m:+5m", str(fixture / "client_key.pub")], check=True,
    )

    # Reserve an available loopback port for the test server.
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]

    (fixture / "remote").mkdir()
    (fixture / "authorized_jump_key").write_bytes((fixture / "jump key's file.pub").read_bytes())
    (fixture / "sshd_config").write_text(
        f"Port {port}\nListenAddress 127.0.0.1\n"
        f"HostKey {fixture / 'host_key'}\n"
        f"AuthorizedKeysFile {fixture / 'client_key.pub'} {fixture / 'authorized_jump_key'}\n"
        f"TrustedUserCAKeys {fixture / 'user_ca.pub'}\n"
        f"PidFile {fixture / 'pid'}\nStrictModes no\nUsePAM no\nPasswordAuthentication no\n"
        "Subsystem sftp /usr/libexec/sftp-server\n"
    )
    for name, host_key in (("ssh_config", "host_key"), ("fresh_config", None), ("mismatch_config", "wrong_host_key")):
        known_hosts = fixture / (name + ".known_hosts")
        if host_key:
            public_key = (fixture / (host_key + ".pub")).read_text()
            known_hosts.write_text(f"[127.0.0.1]:{port} {public_key}")
        (fixture / name).write_text(
            "Host routed middle\n  ProxyCommand /usr/bin/false\n"
            f"Host loopback routed middle\n  HostName 127.0.0.1\n  User {username}\n  Port {port}\n"
            f"  UserKnownHostsFile {known_hosts}\n  GlobalKnownHostsFile /dev/null\n"
        )

    with (fixture / "sshd.log").open("w+") as log:
        server = subprocess.Popen(
            ["/usr/sbin/sshd", "-D", "-e", "-f", str(fixture / "sshd_config")], stderr=log
        )
        try:
            for _ in range(40):
                log.seek(0)
                if "Server listening" in log.read():
                    break
                if server.poll() is not None:
                    raise RuntimeError("Temporary SSH server failed to start.")
                time.sleep(0.05)
            else:
                raise RuntimeError("Timed out starting the temporary SSH server.")
            completed = subprocess.run([str(tool), str(fixture)], timeout=35, start_new_session=True)
            if completed.returncode:
                log.seek(0)
                print(log.read(), end="")
                raise SystemExit(completed.returncode)
        finally:
            server.terminate()
            server.wait(timeout=5)
