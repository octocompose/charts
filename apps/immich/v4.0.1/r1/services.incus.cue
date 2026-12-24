@if(incus)

package immich

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-specific wiring for values.storage.pool (see config.incus.cue). Only
// loaded when the operator is incus; the compose network - CIDR and static
// addresses - is the network library's job (lib/network), wired by the chart.

// Storage pool placement for the named volumes, mirroring the base chart's
// conditions: a volume bound to an external name is not placed.
volumes: {
	if values.storage.library == "" {
		library: (st.#Pool & {s: pool: values.storage.pool}).out
	}
	"model-cache": (st.#Pool & {s: pool: values.storage.pool}).out
	if values.storage.postgres == "" {
		postgres: (st.#Pool & {s: pool: values.storage.pool}).out
	}
	if values.monitoring {
		prometheus: (st.#Pool & {s: pool: values.storage.pool}).out
	}
}
