package caddy

import (
	"strings"

	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
	cf "github.com/octocompose/charts/packages/caddybuilds/caddy-cloudflare:pkg"
	cd "github.com/octocompose/charts/packages/library/caddy:pkg"
)

// The chosen image lineage: the official alpine image, or the caddybuilds one
// with the DNS provider modules. The v2.11 track is the tightest pin the
// packages carry, so a 2.12 release does not move this chart on its own.
_flavors: {
	"caddy":            cd.tags."v2.11"
	"caddy-cloudflare": cf.tags."v2.11"
}
_flavor: _flavors[values.flavor]

// The provider token and the sidecar's Incus token are prompted at deploy
// time, never stored here.
secrets: {
	if values.flavor == "caddy-cloudflare" {
		cloudflare_api_token: {
			environment: "CLOUDFLARE_API_TOKEN"
			"x-octocompose": prompt: true
		}
	}
	if values.templated.enabled {
		incus_token: {
			environment: "INCUS_TOKEN"
			"x-octocompose": prompt: true
		}
	}
}

// The network (lib/network): values.network holds the CIDR pair and any
// static addresses, prompted at init. An existing engine network can be
// attached by name instead, which is what a deployment on a pre-made bridge
// does; the CIDR pair then still drives the static addresses.
values: network: net.#Values
values: network: {
	// Attach to an existing engine network by name (e.g. incusbr0). Empty
	// uses the project network, configured from the pair above when answered.
	external: *"" | string @init(prompt)

	// Hand the network the gateway role: on Incus the bridge address lives on
	// the network rather than on a container. Rendered on incus only.
	gateway_role: *false | bool @init(prompt)
}

if values.network.external != "" {
	networks: default: {
		external: true
		name:     values.network.external
	}
}

if values.network.external == "" && values.network.subnet != "" && values.network.gateway != "" {
	networks: default: (net.#Network & {s: values.network}).out
}

(net.#Static & {s: values.network}).out

// The published ports (lib/ports): only the external instance answers on the
// host, keyed by its unprefixed name and taken from the chosen package's own
// #Ports (80 and 443, unpublished by default).
values: ports: "external": (_flavor & {}).#Ports

// The instances to render, external always and internal on request.
_instances: [for n in ["external", "internal"] if n == "external" || values.internal {n}]

// caddy refuses to start without a config, and the templated sidecar rewrites
// this one as soon as it can reach the instance.
_seed: """
	if [ ! -f /config/Caddyfile ]; then
		cat > /config/Caddyfile <<'EOF'
	{
		admin localhost:2019
	}
	:80 {
		respond "Caddy initializing..." 503
	}
	EOF
	fi
	exec caddy run --config /config/Caddyfile --adapter caddyfile
	"""

_sites: [if values.sites != "" {"\(values.sites):/var/www:ro"}]

_environment: {
	if values.acme_email != "" {
		ACME_EMAIL: values.acme_email
	}
	if values.flavor == "caddy-cloudflare" {
		CLOUDFLARE_API_TOKEN: "${CLOUDFLARE_API_TOKEN}"
	}
}

// One target per answered instance: its label prefix, the preset, the project,
// the rendered instance name the sidecar looks up, and its template.
_targets: strings.Join([
	for name, cfg in values.templated.instances {
		"\(cfg.target),preset=\(values.templated.preset),project=\(values.templated.project),instance=\(values.prefix)\(name),template=\(cfg.template)"
	},
], " ")

services: {
	"\(values.prefix)external": (_flavor & {
		restart:     "unless-stopped"
		command:     ["/bin/sh", "-c", _seed]
		environment: _environment
		volumes: [
			"config-external:/config",
			"logs-external:/var/log/caddy",
			"data:/data",
			..._sites,
		]
		if values.flavor == "caddy-cloudflare" {
			secrets: ["cloudflare_api_token"]
		}
		(pt.#Publish & {s: values.ports.external}).out
	})

	if values.internal {
		"\(values.prefix)internal": (_flavor & {
			restart:     "unless-stopped"
			command:     ["/bin/sh", "-c", _seed]
			environment: _environment
			volumes: [
				"config-internal:/config",
				"logs-internal:/var/log/caddy",
				"data:/data",
				..._sites,
			]
			if values.flavor == "caddy-cloudflare" {
				secrets: ["cloudflare_api_token"]
			}
		})
	}

	if values.templated.enabled {
		"\(values.prefix)templated": {
			image:   values.templated.image
			restart: "unless-stopped"
			// Every rendered instance must be up before the sidecar reads its
			// labels; the package healthcheck only proves the binary runs.
			depends_on: {
				for name in _instances {
					"\(values.prefix)\(name)": condition: "service_healthy"
				}
			}
			environment: {
				INCUS_TEMPLATED_INCUS:         values.templated.incus
				INCUS_TEMPLATED_DATA_DIR:      values.templated.data_dir
				INCUS_TEMPLATED_TARGETS:       _targets
				INCUS_TEMPLATED_HTTP_ADDRESS:  values.templated.http_address
				INCUS_TEMPLATED_LOG:           values.templated.log
				INCUS_TEMPLATED_TEMPLATES_DIR: values.templated.templates_dir
			}
			secrets: ["incus_token"]
			volumes: [
				"caddy-config:\(values.templated.data_dir)",
				{
					type:      "bind"
					source:    values.templated.templates
					target:    values.templated.templates_dir
					read_only: true
				},
			]
		}
	}
}

volumes: {
	"config-external": {}
	"logs-external":   {}
	"data":            {}
	if values.internal {
		"config-internal": {}
		"logs-internal":   {}
	}
	if values.templated.enabled {
		"caddy-config": {}
	}
}
