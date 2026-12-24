@if(incus)

package penpot

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-specific wiring for values.storage.pool (see config.incus.cue). Only
// loaded when the operator is incus; the compose network - CIDR and static
// addresses - is the network library's job (lib/network), wired by the chart.

// Storage pool placement for the named volumes.
volumes: {
	"postgres_v15": (st.#Pool & {s: pool: values.storage.pool}).out
	"assets":       (st.#Pool & {s: pool: values.storage.pool}).out
}
