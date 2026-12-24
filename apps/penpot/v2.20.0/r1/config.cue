package penpot

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"penpot-" | string @init(prompt)

	public_uri: string & =~"^https?://" @init(default="http://localhost:9001")
	flags:      *"disable-email-verification enable-prepl-server disable-secure-session-cookies" | string

	// Optional satellite services. admin-console is not required by penpot;
	// mcp additionally needs the enable-mcp flag (added automatically).
	admin_console: *false | bool @init(prompt)
	mcp:           *false | bool @init(prompt)
	exporter:      *false | bool @init(prompt)
	secret_key:    *"change-this-insecure-key" | string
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
		// When true, octo init also asks the SMTP settings below.
		enabled:  *false | bool                  @init(prompt)
		host:     *"mail.example.com" | string   @init(prompt, on="values.smtp.enabled")
		from:     *"penpot@example.com" | string @init(prompt, on="values.smtp.enabled")
		reply_to: *from | string                 @init(on="values.smtp.enabled")
		port:     *587 | int & >0 & <=65535      @init(on="values.smtp.enabled")
		username: *"penpot" | string             @init(on="values.smtp.enabled")
		password: *"penpot" | string             @init(on="values.smtp.enabled")
		tls:      *true | bool                   @init(on="values.smtp.enabled")
		ssl:      *false | bool                  @init(on="values.smtp.enabled")
	}
}
