# dnscrypt-proxy

`klutchell/dnscrypt-proxy`, an encrypted DNS forwarder (DNSCrypt and DoH).
Pinned reference:
`octocompose.dev/v1/packages/klutchell/dnscrypt-proxy@v2.1.21/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v2`, `latest` | `docker.io/klutchell/dnscrypt-proxy:2.1.21` | `v2.1.21/r1` |

## What `#Service` gives you

`image`, `restart: always`, and `#Ports` with `53/tcp` and `53/udp`
unpublished by default — a forwarder usually sits behind a reverse proxy or an
authoritative server rather than on the host's port 53.

## What your chart supplies

- `/config` mounted read-only with `dnscrypt-proxy.toml` (and any
  `forwarding-rules.txt` it references)
- `/storage` as a volume for the cached resolver lists
- `user: "0"` where the runtime cannot grant the image's user
  `CAP_NET_BIND_SERVICE`: the server binds `:53` in-container, and drops its
  privileges once bound

A minimal configuration that forwards one zone to an internal authoritative
server and resolves everything else over DNSCrypt/DoH:

```toml
listen_addresses = ['0.0.0.0:53']
forwarding_rules = '/config/forwarding-rules.txt'

[sources]
[sources.public-resolvers]
urls = ['https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/public-resolvers.md']
cache_file = '/storage/public-resolvers.md'
minisign_key = 'RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3'
refresh_delay = 73
```

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  with the tags re-pointed.
- `python3 scripts/check.py packages packages/klutchell/dnscrypt-proxy` renders
  the version as a compose service and validates it.
