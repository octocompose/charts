package isso

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// The main service is named after the prefix without its trailing "-".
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
values: ports: "isso": {
	"8080": pt.#Host & {host: *"8080" | string}
}

services: "\(_app)": {
	image:   "ghcr.io/isso-comments/isso:0.14.0"
	restart: "unless-stopped"
	(pt.#Publish & {s: values.ports["isso"]}).out
	volumes: ["data:/data"]
	configs: [{
		source: "isso.cfg"
		target: "/config/isso.cfg"
	}]
	healthcheck: {
		test:     ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:8080/admin/"]
		interval: "30s"
		timeout:  "10s"
		retries:  3
	}
}

configs: "isso.cfg": content: """
	[general]
	dbpath = /data/comments.db
	host =
	    \(values.host)
	public-endpoint = \(values.public_endpoint)

	[moderation]
	enabled = true

	[admin]
	enabled = true
	password = \(values.admin_password)
	"""

volumes: "data": {}
