# Importing a pre-existing CA

To import an existing CA instead of creating a new one,
place the following files in the working directory:

* `ca.crt`: CA certificate
* `ca.key`: CA private key
* `crl.pem`: if the existing CA has revoked certificates, preserve its CRL.
  Starting with a new CRL would lose the existing revocation information.

Skip the `--ca` step.

## Certificate serial numbers

If the existing CA uses sequential integer serial numbers, initialize the `serial` file with the serial number of the latest issued certificate. For example, if the latest certificate has serial number `2`, run `echo -n 2 > serial`

If the existing CA uses random or non-sequential serial numbers (or serial numbers that cannot be represented as integers),
you can omit this step. `ovpn-key` will initialize the counter and start issuing certificates from `1`.

## Revoking pre-existing certificates

Existing certificates remain valid and can continue to be used.

To revoke an existing certificate using `ovpn-key --revoke`, its `.crt` file must also be present in the working directory.
For example, to revoke `alice`, place `alice.crt` there.
