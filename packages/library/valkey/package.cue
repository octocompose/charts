// Mutable tag bindings for the valkey package; the immutable #Service
// definitions live in <semver>/r<N>/version.cue.
package pkg

import (
	v8 "github.com/octocompose/charts/packages/library/valkey/v8.1.13/r1:ver"
	v9 "github.com/octocompose/charts/packages/library/valkey/v9.2.2/r1:ver"
)

tags: {
	"v8":     v8.#Service
	"v9":     v9.#Service
	"latest": v9.#Service
}
