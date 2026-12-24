package ncps

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// The main service keeps the prefix without its trailing "-".
// The network (lib/network): values.network holds the CIDR pair and any
// static addresses, prompted at init; the ipam block renders once the pair
// is answered and every answered static becomes an attachment. Services
// attach to the implicit default network otherwise.
values: network: net.#Values

if values.network.subnet != "" && values.network.gateway != "" {
	networks: default: (net.#Network & {s: values.network}).out
}

(net.#Static & {s: values.network}).out

// The published ports (lib/ports): values.ports holds each publishing
// service's bindings, keyed by the service's unprefixed name and filled
// from pt.#Host with the chart's default host side, prompted at init;
// pt.#Publish renders them into compose-spec ports, leaving an empty host
// side unpublished.
values: ports: "ncps": {
	"8501": pt.#Host & {host: *"8501" | string}
}

services: "\(_app)": {
	image:   "ghcr.io/kalbasit/ncps:v0.10.1"
	restart: "unless-stopped"
	(pt.#Publish & {s: values.ports["ncps"]}).out
	volumes: ["storage:/storage"]
	pre_start: [
		{
			image:   "docker.io/library/busybox:glibc"
			command: ["/bin/sh", "-c", "mkdir -m 0755 -p /storage/var && mkdir -m 0700 -p /storage/var/ncps && mkdir -m 0700 -p /storage/var/ncps/db"]
		},
		{
			command: ["/bin/ncps", "migrate", "up", "--cache-database-url=sqlite:/storage/var/ncps/db/db.sqlite", "--analytics-reporting-enabled=false"]
		},
	]
	command: [
		"/bin/ncps",
		"serve",
		"--analytics-reporting-enabled=false",
		"--cache-hostname=\(values.hostname)",
		"--cache-storage-local=/storage",
		"--cache-database-url=sqlite:/storage/var/ncps/db/db.sqlite",
		for u in values.upstreams {
			"--cache-upstream-url=\(u.url)"
		},
		for u in values.upstreams {
			"--cache-upstream-public-key=\(u.public_key)"
		},
		"--cache-upstream-dialer-timeout=15s",
		"--cache-upstream-response-header-timeout=30s",
	]
}

volumes: "storage": {}
