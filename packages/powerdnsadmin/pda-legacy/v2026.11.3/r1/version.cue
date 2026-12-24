package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

// #Service is the service body of this pda-legacy version; charts embed
// it as the service's value. The image serves the PowerDNS-Admin web UI
// on :80 and keeps uploads under /app/upload; the consuming chart wires
// the environment (database URI, gunicorn tuning), the upload volume and
// the port publishing.
#Service: {
	image:   *"docker.io/powerdnsadmin/pda-legacy:2026.11.3" | string
	restart: *"unless-stopped" | string
	healthcheck: {
		test:         *"wget -q --spider http://127.0.0.1:80" | string
		interval:     *"10s" | string
		timeout:      *"5s" | string
		retries:      *3 | int
		start_period: *"1m" | string
	}

	// #Ports (lib/ports) is the ports this service can publish: charts bind
	// it into their values.ports for the service, and render the service's
	// ports with pt.#Publish. Empty host sides leave the ports
	// unpublished, which is this package's default.
	#Ports: {
		"80": pt.#Host & {host: *"" | string}
	}
	...
}
