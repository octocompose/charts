package valkey

#Service: {
	image:   *"docker.io/valkey/valkey:8.1.12" | string
	restart: *"always" | string
	healthcheck: {
		test:         *["CMD-SHELL", "valkey-cli ping | grep PONG"] | [...string]
		interval:     *"1s" | string
		timeout:      *"3s" | string
		retries:      *5 | int
		start_period: *"3s" | string
	}
	...
}
