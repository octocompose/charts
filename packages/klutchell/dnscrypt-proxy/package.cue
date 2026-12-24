// Mutable tag bindings for the dnscrypt-proxy package; the immutable
// #Service definitions live in <semver>/r<N>/version.cue.
package pkg

import v2 "github.com/octocompose/charts/packages/klutchell/dnscrypt-proxy/v2.1.22/r1:ver"

tags: {
	"v2":     v2.#Service
	"latest": v2.#Service
}
