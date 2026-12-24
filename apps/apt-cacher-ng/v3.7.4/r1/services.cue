package aptcacherng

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
values: ports: "apt-cacher-ng": {
	"3142": pt.#Host & {host: *"3142" | string}
}

services: {
	"\(_app)": {
		image:      "docker.io/sameersbn/apt-cacher-ng:3.7.4-20220421"
		entrypoint: "/sbin/entrypoint.sh /usr/sbin/apt-cacher-ng AllowUserPorts=3142"
		restart:    "unless-stopped"
		(pt.#Publish & {s: values.ports["apt-cacher-ng"]}).out
		volumes: ["data:/var/cache/apt-cacher-ng"]
		configs: [{
			source: "acng.conf"
			target: "/etc/apt-cacher-ng/acng.conf"
		}]
	}
}

configs: "acng.conf": content: """
	CacheDir: /var/cache/apt-cacher-ng
	LogDir: /var/log/apt-cacher-ng
	Port: 3142
	ReportPage: acng-report.html
	ForeGround: 1
	"""

volumes: "data": {}
