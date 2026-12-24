// Mutable tag bindings and flavor channels for the mariadb package; the
// immutable #Service definitions live in <semver>/r<N>/version.cue.
package pkg

import (
	v12 "github.com/octocompose/charts/packages/library/mariadb/v12.3.4/r1:ver"
	v13 "github.com/octocompose/charts/packages/library/mariadb/v13.1.2/r1:ver"
)

tags: {
	"v12":           v12.#Service
	"v13":           v13.#Service
	"v13-ubi":       v13.variants."ubi"
	"latest":        v13.#Service
	"latest-ubi":    v13.variants."ubi"
}

channels: {
	ubi: ["ubi10", "ubi9", "ubi"]
}
