"""Project-scoped SSH utilities. Credentials stay in ignored .local/server.json."""
from pathlib import Path
import base64
import hashlib
import json
import paramiko

ROOT = Path(__file__).resolve().parents[1]


def connect():
    config = json.loads((ROOT / '.local/server.json').read_text(encoding='utf-8'))
    client = paramiko.SSHClient()
    client.load_system_host_keys()

    class PinnedHost(paramiko.MissingHostKeyPolicy):
        def missing_host_key(self, client, hostname, key):
            fingerprint = hashlib.md5(key.asbytes()).hexdigest()
            if fingerprint != '46e09f3c155d262d62740bce1bb3bb3e':
                raise paramiko.SSHException('Server host key changed')

    client.set_missing_host_key_policy(PinnedHost())
    client.connect(config['host'], username=config['username'], password=config['password'],
                   timeout=20, look_for_keys=False, allow_agent=False)
    return client


def run(client, command, stdin=None, timeout=60):
    inp, out, err = client.exec_command(command, timeout=timeout)
    if stdin is not None:
        inp.write(stdin)
        inp.channel.shutdown_write()
    output = out.read().decode('utf-8', errors='replace')
    errors = err.read().decode('utf-8', errors='replace')
    code = out.channel.recv_exit_status()
    if code:
        raise RuntimeError(f'Remote command failed ({code}): {errors or output}')
    return output


if __name__ == '__main__':
    import sys
    client = connect()
    try:
        print(run(client, sys.argv[1]), end='')
    finally:
        client.close()
