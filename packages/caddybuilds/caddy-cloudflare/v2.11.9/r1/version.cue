package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

// #Service is the service body of this caddy-cloudflare version; charts
// embed it as the service's value. It carries the same runtime contract as
// the official image (Caddyfile at /config, certificates in /data, logs in
// /var/log/caddy), plus the DNS provider modules the cloudflare ACME
// challenge needs.
#Service: {
	image:   *"ghcr.io/caddybuilds/caddy-cloudflare:2.11.9" | string
	restart: *"always" | string

	// The binary, not the admin API: the slim variant carries neither wget
	// nor curl, so a probe has to work with what every variant shares.
	healthcheck: {
		test:         *["CMD", "caddy", "version"] | [...string]
		interval:     *"30s" | string
		timeout:      *"5s" | string
		retries:      *3 | int
		start_period: *"5s" | string
	}

	// #Ports (lib/ports) is the ports this service can publish: charts bind
	// it into their values.ports for the service, and render the service's
	// ports with pt.#Publish. Empty host sides leave the ports
	// unpublished, which is this package's default.
	#Ports: {
		"80":  pt.#Host & {host: *"" | string}
		"443": pt.#Host & {host: *"" | string}
	}
	...
}

variants: {
	"alpine": #Service & {image: "ghcr.io/caddybuilds/caddy-cloudflare:2.11.9-alpine"}
	"slim":   #Service & {image: "ghcr.io/caddybuilds/caddy-cloudflare:2.11.9-slim"}
}
