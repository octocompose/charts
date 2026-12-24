package ver

import pt "github.com/octocompose/charts/lib/ports/r1:ports"

// #Service is the service body of this caddy version; charts embed it as
// the service's value. The image ships no Caddyfile: the consuming chart
// mounts one at /config/Caddyfile and seeds it on first start, and keeps
// /data and /var/log/caddy for certificates and logs.
//
// The alpine image is the version's default because the deployments run it,
// and the suffix-free upstream tag is the Debian build: a variant codename
// has to be a tag suffix here, so the Debian image is reached by overriding
// `image` rather than through `variants:` (as postgres v18 does with alpine).
#Service: {
	image:   *"docker.io/library/caddy:2.11.9-alpine" | string
	restart: *"always" | string

	// The binary, not the admin API: the Debian variant carries neither
	// wget nor curl, so a probe has to work with what both images share.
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
