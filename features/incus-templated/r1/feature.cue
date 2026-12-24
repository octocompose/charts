// Package feature is the incus-templated feature: per-service label
// payloads that the incus-templated sidecar reads off the instances.
//
// octoctl activates the feature per operator+context from the deployment's
// x-octocompose.octoctl.features block, fills #Values with that block's
// `values`, and evaluates #Service once per rendered service into the
// overlay's services.<name>.
package feature

// #Feature is the part octoctl reads.
#Feature: {
	// #Values is the schema of the deployment's
	// x-octocompose.octoctl.features.incus-templated.<operator>.<context>.values
	// block: per rendered service, one payload per declared target.
	//
	// A payload is the label value (string) or its dotted sub-keys
	// ({subkey: value}); octoctl normalizes strings to {"": value} before
	// evaluation, so #Service sees a uniform {[subkey]: string} per target.
	#Values: {
		services: [string]: {[string]: string | {[string]: string}}
	}

	// #Service turns one service's payload into labels; octoctl fills `s`
	// with the service's #Values.services entry. An empty payload renders
	// nothing.
	#Service: {
		s: [string]: {[string]: string}
		out: {
			for target, sub in s {
				for k, v in sub {
					if k == "" {
						labels: {"\(target)": v}
					}
					if k != "" {
						labels: {"\(target).\(k)": v}
					}
				}
			}
		}
	}

	// context is the optional schema of the activation block's non-values
	// keys. The deployment declares its label targets here; #Service payload
	// keys must be among them.
	context?: {
		targets: [string]: {[string]: string}
	}
}
