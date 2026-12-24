package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

// #Service is the service body of this mariadb version; charts embed it
// as the service's value.
#Service: {
	image:   *"docker.io/library/mariadb:13.1.2" | string
	restart: *"always" | string
	healthcheck: {
		test:         *["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"] | [...string]
		interval:     *"10s" | string
		timeout:      *"5s" | string
		retries:      *12 | int
		start_period: *"60s" | string
	}

	// #Ports (lib/ports) is the ports this service can publish: charts bind
	// it into their values.ports for the service, and render the service's
	// ports with pt.#Publish. Empty host sides leave the ports
	// unpublished, which is this package's default.
	#Ports: {
		"3306": pt.#Host & {host: *"" | string}
	}
	...
}

variants: {
	"ubi": #Service & {image: "docker.io/library/mariadb:13.1.2-ubi"}
}
