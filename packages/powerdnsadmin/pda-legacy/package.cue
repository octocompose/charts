// Mutable tag bindings for the pda-legacy package; the immutable
// #Service definitions live in <semver>/r<N>/version.cue.
package pkg

import v2026 "github.com/octocompose/charts/packages/powerdnsadmin/pda-legacy/v2026.11.3/r1:ver"

tags: {
	"v2026":  v2026.#Service
	"latest": v2026.#Service
}
