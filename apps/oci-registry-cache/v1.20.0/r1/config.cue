package ociregistrycache

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"oci-registry-cache-" | string @init(prompt)

	image:     *"direct-quay.io/appzygy/ociregistry:1.20.0" | string
	// Host port the registry listens on.
	port:      *8080 | int & >0 & <=65535
	log_level: *"info" | "debug" | "info" | "warn" | "error"

	// The server has no revalidation TTL, so eviction is what bounds the
	// cache: an image not pulled for `duration` is dropped and refetched on
	// the next request.
	prune: {
		enabled:   *true | bool
		type:      *"accessed" | string
		duration:  *"7d" | string
		frequency: *"12h" | string
		count:     *100 | int & >0
	}
}
