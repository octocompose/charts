// v18 has no suffix-free upstream track, so the alpine image is the version's
// default and v18-alpine / latest-alpine bind #Service, not a variant.
package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

#Service: {
	image:       *"docker.io/library/postgres:18.7-alpine3.24" | string
	restart:     *"always" | string
	stop_signal: *"SIGINT" | string
	healthcheck: {
		test:         *["CMD-SHELL", "pg_isready -U $${POSTGRES_USER:-postgres} -d $${POSTGRES_DB:-postgres}"] | [...string]
		interval:     *"2s" | string
		timeout:      *"10s" | string
		retries:      *5 | int
		start_period: *"2s" | string
	}
	// #Ports (lib/ports) is the ports this service can publish: charts bind
	// it into their values.ports for the service, and render the service's
	// ports with pt.#Publish. Empty host sides leave the ports
	// unpublished, which is this package's default.
	#Ports: {
		"5432": pt.#Host & {host: *"" | string}
	}
	...
}
