// Mutable tag bindings for the caddy package; the immutable #Service
// definitions live in <semver>/r<N>/version.cue.
package pkg

import v2 "github.com/octocompose/charts/packages/library/caddy/v2.11.9/r1:ver"

tags: {
	"v2":     v2.#Service
	"v2.11":  v2.#Service
	"latest": v2.#Service
}
