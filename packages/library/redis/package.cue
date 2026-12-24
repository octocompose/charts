// Mutable tag bindings for the redis package; the immutable #Service
// definitions live in <semver>/r<N>/version.cue.
package pkg

import (
	v7 "github.com/octocompose/charts/packages/library/redis/v7.4.12/r1:ver"
	v8 "github.com/octocompose/charts/packages/library/redis/v8.12.2/r1:ver"
)

tags: {
	"v7":     v7.#Service
	"v8":     v8.#Service
	"latest": v8.#Service
}
