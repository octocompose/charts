package vaultwarden

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// The admin panel token is generated at deploy time, never stored here.
// Vaultwarden also accepts an argon2 PHC string instead of a plaintext
// token, so a deployment may override this secret with a hash.
secrets: admin_token: {
	environment: "ADMIN_TOKEN"
	"x-octocompose": generate: "urlsafe:48"
}

// The network (lib/network): values.network holds the CIDR pair and any
// static addresses, prompted at init; the ipam block renders once the pair
// is answered and every answered static becomes an attachment. Services
// attach to the implicit default network otherwise.
values: network: net.#Values

if values.network.subnet != "" && values.network.gateway != "" {
	networks: default: (net.#Network & {s: values.network}).out
}

(net.#Static & {s: values.network}).out

// The published ports (lib/ports): the web UI, keyed by the service's
// unprefixed name and prompted at init; pt.#Publish renders the binding into
// compose-spec ports, leaving an empty host side unpublished when a reverse
// proxy fronts the server.
values: ports: "vaultwarden": {
	"80": pt.#Host & {host: *"8080" | string}
}

// /data: a managed volume by default, a host directory when values.data is
// set.
_dataMount: string
if values.data == "" {
	_dataMount: "data:/data"
}
if values.data != "" {
	_dataMount: "\(values.data):/data"
}

services: "\(_app)": {
	image:   "docker.io/vaultwarden/server:1.37.5"
	restart: "unless-stopped"
	volumes: [_dataMount]
	environment: {
		TZ:              values.timezone
		DOMAIN:          values.domain
		SIGNUPS_ALLOWED: "\(values.signups)"
		ADMIN_TOKEN:     "${ADMIN_TOKEN}"
	}
	secrets: ["admin_token"]
	(pt.#Publish & {s: values.ports[meta.name]}).out
	healthcheck: {
		test:         ["CMD", "curl", "-fsS", "http://127.0.0.1/alive"]
		interval:     "30s"
		timeout:      "5s"
		retries:      3
		start_period: "10s"
	}
}

volumes: "data": {}
