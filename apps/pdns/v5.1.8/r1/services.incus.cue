@if(incus)

package pdns

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-specific wiring for values.storage.pool (see config.incus.cue).
// Storage pool placement for the named volumes, mirroring the base chart's
// conditions: the admin volume only exists when the admin UI runs.
volumes: {
	"mariadb":      (st.#Pool & {s: pool: values.storage.pool}).out
	"mariadb-init": (st.#Pool & {s: pool: values.storage.pool}).out
	"dnscrypt":     (st.#Pool & {s: pool: values.storage.pool}).out
	if values.admin {
		"pdnsadmin": (st.#Pool & {s: pool: values.storage.pool}).out
	}
}
