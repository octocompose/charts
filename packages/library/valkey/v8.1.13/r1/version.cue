package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

#Service: {
	image:   *"docker.io/valkey/valkey:8.1.13" | string
	restart: *"always" | string
	healthcheck: {
		test:         *["CMD-SHELL", "valkey-cli ping | grep PONG"] | [...string]
		interval:     *"1s" | string
		timeout:      *"3s" | string
		retries:      *5 | int
		start_period: *"3s" | string
	}
	// #Ports (lib/ports) is the ports this service can publish: charts bind
	// it into their values.ports for the service, and render the service's
	// ports with pt.#Publish. Empty host sides leave the ports
	// unpublished, which is this package's default.
	#Ports: {
		"6379": pt.#Host & {host: *"" | string}
	}
	...
}
