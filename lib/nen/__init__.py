# Nen: a vow, a check, one draft PR. latent/0001-nen.md is the design.
GREEN, RED, UNVERIFIED, USAGE = 0, 1, 2, 64


class CouldNot(Exception):
    """Nen could not verify. The message says why; the exit code is 2, never 1."""
