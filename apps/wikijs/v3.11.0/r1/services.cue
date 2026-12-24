package wikijs

import (
	pg "github.com/octocompose/charts/packages/library/postgres:pkg"
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// The postgres password is generated at deploy time, never stored here.
// Mounted as a compose secret file; both services read it via *_FILE
// variables (wiki.js >= 3.0.1 supports DB_PASS_FILE).
secrets: postgres_password: {
	"x-octocompose": generate: "urlsafe:32"
}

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
values: ports: "wiki": {
	"3000": pt.#Host & {host: *"3000" | string}
}

// The postgres package's publishable ports (lib/ports via
// packages/library/postgres): bound the same way, under the
// service's unprefixed name.
values: ports: postgres: (pg.tags."v18-alpine" & {}).#Ports

services: {
	"\(values.prefix)database": pg.tags."v18-alpine" & {
		restart: "unless-stopped"
		volumes: ["database:/var/lib/postgresql/data"]
		environment: {
			POSTGRES_DB:            values.db.name
			POSTGRES_USER:          values.db.user
			POSTGRES_PASSWORD_FILE: "/run/secrets/postgres_password"
		}
		secrets: ["postgres_password"]
		healthcheck: {
			interval:     "30s"
			timeout:      "10s"
			retries:      3
			start_period: "90s"
		}
	}

	"\(values.prefix)wiki": {
		image:   "ghcr.io/requarks/wiki:3.11.0"
		restart: "unless-stopped"
		(pt.#Publish & {s: values.ports["wiki"]}).out
		init: true
		depends_on: "\(values.prefix)database": {
			condition: "service_healthy"
			restart:   true
		}
		environment: {
			TZ:           values.timezone
			DB_TYPE:      "postgres"
			DB_HOST:      "\(values.prefix)database"
			DB_PORT:      "5432"
			DB_USER:      values.db.user
			DB_PASS_FILE: "/run/secrets/postgres_password"
			DB_NAME:      values.db.name
		}
		secrets: ["postgres_password"]
		healthcheck: {
			test:     "wget -q --spider http://127.0.0.1:3000"
			interval: "30s"
			timeout:  "10s"
			retries:  3
		}
	}
}

volumes: "database": {}
