package leafwiki

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// The JWT signing secret is generated and the admin password prompted at
// deploy time, never stored here.
secrets: {
	jwt_secret: {
		environment: "JWT_SECRET"
		"x-octocompose": generate: "urlsafe:64"
	}
	admin_password: {
		environment: "ADMIN_PASSWORD"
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
values: ports: "wiki": {
	"8080": pt.#Host & {host: *"8080" | string}
}

services: "\(values.prefix)wiki": {
	image:   "ghcr.io/perber/leafwiki:v0.15.2"
	restart: "unless-stopped"
	user:    "1000:1000"
	(pt.#Publish & {s: values.ports["wiki"]}).out
	volumes: ["data:/app/data"]
	environment: {
		TZ:                             values.timezone
		LEAFWIKI_JWT_SECRET:            "${JWT_SECRET}"
		LEAFWIKI_ADMIN_PASSWORD:        "${ADMIN_PASSWORD}"
		LEAFWIKI_ALLOW_INSECURE:        "\(values.allow_insecure)"
		LEAFWIKI_PUBLIC_ACCESS:         "\(values.public_access)"
		LEAFWIKI_ENABLE_REVISION:       "\(values.enable_revision)"
		LEAFWIKI_ENABLE_LINK_REFACTOR:  "\(values.enable_link_refactor)"
		LEAFWIKI_GIT_BACKUP:            "\(values.git_backup)"
		LEAFWIKI_GIT_BACKUP_REMOTE:     values.git_backup_remote
		LEAFWIKI_GIT_BACKUP_BRANCH:     values.git_backup_branch
		LEAFWIKI_GIT_BACKUP_INTERVAL:   values.git_backup_interval
		LEAFWIKI_INJECT_CODE_IN_HEADER: values.inject_code_in_header
	}
	secrets: ["jwt_secret", "admin_password"]
}

volumes: "data": {}
