@if(incus)

package caddy

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-specific wiring for values.storage.pool (see config.incus.cue).
// Storage pool placement for the named volumes, mirroring the base chart's
// conditions.
volumes: {
	"config-external": (st.#Pool & {s: pool: values.storage.pool}).out
	"logs-external":   (st.#Pool & {s: pool: values.storage.pool}).out
	"data":            (st.#Pool & {s: pool: values.storage.pool}).out
	if values.internal {
		"config-internal": (st.#Pool & {s: pool: values.storage.pool}).out
		"logs-internal":   (st.#Pool & {s: pool: values.storage.pool}).out
	}
	if values.templated.enabled {
		"caddy-config": (st.#Pool & {s: pool: values.storage.pool}).out
	}
}

// values.network.gateway_role hands the network the gateway role, which is how the
// bridge address lands on the network instead of on a container.
if values.network.gateway_role {
	networks: default: "x-incus-compose": gateway: true
}
