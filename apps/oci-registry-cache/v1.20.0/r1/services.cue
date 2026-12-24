package ociregistrycache

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// Docker Hub credentials. Leave empty to pull anonymously; a token raises
// the rate limit. Sourced from the DOCKERIO_USER / DOCKERIO_TOKEN environment
// at deploy time, never stored in the chart.
secrets: {
	dockerio_user: environment: "DOCKERIO_USER"
	dockerio_token: {
		environment: "DOCKERIO_TOKEN"
		"x-octocompose": prompt: true
	}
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

// The published ports (lib/ports): values.ports holds each publishing
// service's bindings, keyed by the service's unprefixed name and filled
// from pt.#Host with the chart's default host side, prompted at init;
// pt.#Publish renders them into compose-spec ports, leaving an empty host
// side unpublished.
values: ports: "registry": {
	"8080": pt.#Host & {host: *"8080" | string}
}

services: "\(values.prefix)registry": {
	image:   values.image
	restart: "unless-stopped"
	(pt.#Publish & {s: values.ports["registry"]}).out
	command: ["/ociregistry/server", "--config-file=/etc/ociregistry/config.yaml", "serve"]
	volumes: ["cache:/var/lib/ociregistry"]
	configs: [{
		source: "ociregistry"
		target: "/etc/ociregistry/config.yaml"
		uid:    "65532"
		gid:    "65532"
		mode:   "0400"
	}]
	secrets: ["dockerio_user", "dockerio_token"]
}

// https://aceeric.github.io/ociregistry/configuring-the-server/
configs: ociregistry: content: """
	port: 8080
	logLevel: \(values.log_level)
	imagePath: /var/lib/ociregistry

	registries:
	  - name: docker.io
	    auth:
	      user: ${DOCKERIO_USER:-}
	      password: ${DOCKERIO_TOKEN:-}

	pruneConfig:
	  enabled: \(values.prune.enabled)
	  type: \(values.prune.type)
	  duration: \(values.prune.duration)
	  frequency: \(values.prune.frequency)
	  count: \(values.prune.count)
	"""

volumes: "cache": {}
