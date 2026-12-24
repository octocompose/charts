// Mutable tag bindings for the caddy-cloudflare package; the immutable
// #Service definitions live in <semver>/r<N>/version.cue.
//
// This is a separate package from library/caddy on purpose: the image is a
// different repository with the DNS provider modules compiled in, so its
// tags are not variants of the official caddy image.
package pkg

import v2 "github.com/octocompose/charts/packages/caddybuilds/caddy-cloudflare/v2.11.9/r1:ver"

tags: {
	"v2":     v2.#Service
	"v2.11":  v2.#Service
	"latest": v2.#Service

	"v2-alpine":     v2.variants."alpine"
	"latest-alpine": v2.variants."alpine"
	"v2-slim":       v2.variants."slim"
	"latest-slim":   v2.variants."slim"
}
