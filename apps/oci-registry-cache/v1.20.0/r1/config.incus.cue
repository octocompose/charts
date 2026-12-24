@if(incus)

package ociregistrycache

import (
	st "github.com/octocompose/charts/lib/incus-storage/r1:incusstorage"
)

// Incus-only storage knob (see the incus-storage library, lib/incus-storage): the pool
// the chart's named volumes are placed on. This file (and this value) only
// exists when the operator is incus, so octo init asks exclusively on incus
// deployments; services.incus.cue consumes it.
values: storage: st.#Values
