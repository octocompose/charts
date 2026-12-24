package caddy

// There is no single app service here: the chart renders one or two caddy
// instances (external, internal) plus an optional templating sidecar, each
// named after the prefix.

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"caddy-" | string @init(prompt)

	// Which image lineage to run. "caddy" is the official alpine image;
	// "caddy-cloudflare" is the caddybuilds image with the DNS provider
	// modules compiled in, needed for `tls { dns cloudflare }`.
	flavor: *"caddy" | "caddy" | "caddy-cloudflare" @init(prompt)

	// ACME registration address (ACME_EMAIL). Empty leaves caddy's default.
	acme_email: *"" | string @init(prompt)

	// Host directory served read-only at /var/www (static sites, ACME http
	// challenges). Empty mounts nothing.
	sites: *"" | string @init(prompt)

	// Run the second, internal instance beside the external one: same image,
	// own config and log volumes, no published ports.
	internal: *true | bool @init(prompt)

	templated: {
		// Run the incus-templated sidecar, which reads the label payloads off
		// the instances and renders their Caddyfiles from the templates.
		enabled: *false | bool @init(prompt)

		// The sidecar image. The Incus API certificate it needs is the
		// deployment's business, not this chart's.
		image: *"ghcr.io/lxc/incus-templated/incus-templated:1.0.0-beta.2" | string @init(prompt)

		// Incus API the sidecar talks to, e.g. https://10.167.160.2:8443.
		incus: *"" | string @init(prompt)

		// Where the sidecar keeps its rendered state (INCUS_TEMPLATED_DATA_DIR),
		// mounted from the caddy-config volume.
		data_dir: *"/var/lib/caddy-config" | string @init(prompt)

		// Address the sidecar serves its status endpoints on.
		http_address: *":9153" | string @init(prompt)

		log: *"INFO" | string @init(prompt)

		// Where the templates are mounted inside the sidecar.
		templates_dir: *"/etc/caddy/templates" | string @init(prompt)

		// The preset and compose project the rendered targets live in.
		preset:  *"caddy" | string @init(prompt)
		project: *"caddy" | string @init(prompt)

		// Host directory holding the Caddyfile templates, mounted read-only at
		// templates_dir.
		templates: *"./templates" | string @init(prompt)

		// One entry per rendered instance, keyed by its short name: the target
		// name the sidecar matches (the label prefix other services carry
		// their Caddyfile payload under) and the template it renders. The
		// INCUS_TEMPLATED_TARGETS list is derived from these.
		instances: {
			external: {
				target:   *"\(values.prefix)external" | string @init(prompt)
				template: *"external.caddyfile" | string       @init(prompt)
			}
			if values.internal {
				internal: {
					target:   *"\(values.prefix)internal" | string @init(prompt)
					template: *"internal.caddyfile" | string       @init(prompt)
				}
			}
		}
	}
}
