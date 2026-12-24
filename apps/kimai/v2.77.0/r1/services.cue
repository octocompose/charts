package kimai

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
	mb "github.com/octocompose/charts/packages/library/mariadb:pkg"
)

// All credentials are generated or prompted at deploy time, never stored here.
secrets: {
	db_password: {
		environment: "DB_PASSWORD"
		"x-octocompose": generate: "urlsafe:32"
	}
	db_root_password: {
		environment: "DB_ROOT_PASSWORD"
		"x-octocompose": generate: "urlsafe:32"
	}
	app_secret: {
		environment: "APP_SECRET"
		"x-octocompose": generate: "urlsafe:64"
	}
	admin_password: {
		environment: "ADMINPASS"
		"x-octocompose": prompt: true
	}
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
values: ports: "kimai": {
	"8001": pt.#Host & {host: *"8080" | string}
}

// The mariadb package's publishable ports (lib/ports via
// packages/library/mariadb): bound the same way, under the
// service's unprefixed name.
values: ports: mariadb: (mb.tags."v12" & {}).#Ports

services: {
	"\(values.prefix)mariadb": mb.tags."v12" & {
		restart: "unless-stopped"
		volumes: ["mariadb:/var/lib/mysql"]
		environment: {
			MARIADB_DATABASE:           values.db.name
			MARIADB_USER:               values.db.user
			MARIADB_PASSWORD_FILE:      "/run/secrets/db_password"
			MARIADB_ROOT_PASSWORD_FILE: "/run/secrets/db_root_password"
		}
		secrets: ["db_password", "db_root_password"]
	}

	"\(_app)": {
		image:   "docker.io/kimai/kimai2:2.77.0"
		restart: "unless-stopped"
		(pt.#Publish & {s: values.ports["kimai"]}).out
		depends_on: "\(values.prefix)mariadb": condition: "service_healthy"
		volumes: ["data:/opt/kimai/var"]
		environment: {
			TZ:            values.timezone
			APP_SECRET:    "${APP_SECRET}"
			TRUSTED_HOSTS: values.trusted_hosts
			ADMINMAIL:     values.adminmail
			ADMINPASS:     "${ADMINPASS}"
			DATABASE_URL:  "mysql://\(values.db.user):${DB_PASSWORD}@\(values.prefix)mariadb/\(values.db.name)?charset=utf8mb4&serverVersion=12-mariadb"
		}
		secrets: ["db_password", "app_secret", "admin_password"]
	}
}

volumes: {
	"data":    {}
	"mariadb": {}
}
