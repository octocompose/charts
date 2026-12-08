package penpot

import "strings"

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
_app: string
if values.prefix == "" {
	_app: "penpot"
}
if values.prefix != "" {
	_app: strings.TrimRight(values.prefix, "-_")
}

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"penpot-" | string @init(prompt)

	public_uri: string & =~"^https?://" @init(default="http://localhost:9001")
	port:       *9001 | int & >0 & <=65535
	flags:      *"disable-email-verification enable-smtp enable-prepl-server disable-secure-session-cookies enable-mcp" | string
	secret_key: *"change-this-insecure-key" | string
	sizes: {
		max_body:           *367001600 | int & >0
		max_multipart_body: *367001600 | int & >=max_body
	}
	valkey: {
		extra_flags: *"--maxmemory 128mb --maxmemory-policy volatile-lfu" | string
	}
	postgres: {
		db:       *"penpot" | string
		user:     *"penpot" | string
		password: *"penpot" | string
		url:      *"postgresql://\(prefix)postgres/\(db)" | string
	}
	smtp: {
		host:     string @init(default="mail.example.com")
		from:     string @init(default="penpot@example.com")
		reply_to: *from | string @init(default="penpot@example.com")
		port:     *587 | int & >0 & <=65535
		username: *"penpot" | string
		password: *"penpot" | string
		tls:      *true | bool
		ssl:      *false | bool
	}
}
