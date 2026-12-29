@if(incus)

package kimai

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-specific wiring for values.storage.pool (see config.incus.cue).
// Storage pool placement for the named volumes.
volumes: {
	"data":    (st.#Pool & {s: pool: values.storage.pool}).out
	"mariadb": (st.#Pool & {s: pool: values.storage.pool}).out
}
