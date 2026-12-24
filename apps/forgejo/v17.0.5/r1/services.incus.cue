@if(incus)

package forgejo

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-specific wiring for values.storage.pool (see config.incus.cue).
// Storage pool placement for the named volumes, mirroring the base chart's
// conditions: the postgres volume only exists with the postgres backend.
volumes: {
	"data": (st.#Pool & {s: pool: values.storage.pool}).out
	if values.database {
		"postgres": (st.#Pool & {s: pool: values.storage.pool}).out
	}
}
