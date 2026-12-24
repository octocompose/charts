package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

// #Service is the service body of this dnscrypt-proxy version; charts embed
// it as the service's value. The image reads its configuration from
// /config/dnscrypt-proxy.toml and caches resolver lists under /storage, both
// of which the consuming chart mounts.
//
// The image binds :53 in-container; runtimes that cannot grant the image's
// user the cap need the service to run as root, which the chart decides.
#Service: {
	image:   *"docker.io/klutchell/dnscrypt-proxy:2.1.22" | string
	restart: *"always" | string

	// #Ports (lib/ports) is the ports this service can publish: charts bind
	// it into their values.ports for the service, and render the service's
	// ports with pt.#Publish. Empty host sides leave the ports
	// unpublished, which is this package's default.
	#Ports: {
		"53/tcp": pt.#Host & {host: *"" | string}
		"53/udp": pt.#Host & {host: *"" | string}
	}
	...
}
