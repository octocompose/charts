// Mutable tag bindings for the postgres package; the immutable #Service
// definitions live in <semver>/r<N>/version.cue. Upstream publishes X.Y
// versions, so the 15.20 image keeps its two-part tag inside a v15.20.0 dir.
package pkg

import (
	v15 "github.com/octocompose/charts/packages/library/postgres/v15.20.0/r1:ver"
	v18 "github.com/octocompose/charts/packages/library/postgres/v18.7.0/r1:ver"
	v19 "github.com/octocompose/charts/packages/library/postgres/v19.0.0/r1:ver"
)

tags: {
	"v15":           v15.#Service
	"v18":           v18.#Service
	"v18-alpine":    v18.#Service
	"v19":           v19.#Service
	"v19-bookworm":  v19.#Service
	"latest":        v19.#Service
	"v19-alpine":    v19.variants."alpine"
	"latest-alpine": v19.variants."alpine"
}
