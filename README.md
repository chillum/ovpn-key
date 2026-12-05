## ovpn-key: key management for OpenVPN [![Gem Version](https://badge.fury.io/rb/ovpn-key.svg)](http://badge.fury.io/rb/ovpn-key)

This utility is designed as [easy-rsa](https://github.com/OpenVPN/easy-rsa) replacement.  
Comes with ease of use and sane defaults.

It uses the OpenSSL API to:
* create a self-signed CA
* create server certificates
* create client certificates and optionally pack them to ZIP files along with the OpenVPN config
* revoke the certificates when needed

It also can be used to manage a non-OpenVPN or non-self signed CA.

### Installation

1. Get [Ruby](https://www.ruby-lang.org/en/documentation/installation/) (3.0 or greater is supported)
2. Run `gem install ovpn-key`

### Working directory structure

The working directory contains everything needed to manage the CA and its certificates. Keep it backed up.

Important: `ca.key` is the CA's private key. Protect it carefully and never distribute it to VPN clients.
Losing it means you can no longer issue certificates or generate updated CRLs for this CA.

There's a flat directory with configuration, generated keys and metadata:
* `ovpn-key.yml`: [configuration](https://github.com/chillum/ovpn-key/blob/master/defaults/ovpn-key.yml)
* `serial`: incremental counter
* `crl.pem`: certificate revocation list, `crl-verify` in OpenVPN's config
* `ca.crt`: public key for the CA
* `ca.key`: private key for the CA

When a certificate named `server` is created, `server.crt` and `server.key` are created.  
The private key is encrypted unless `--nopass` is used.  
When a certificate is revoked, its `.crt` and `.key` files are automatically removed.  
Generating a certificate with existing name will fail, no harm will be done.

### Usage

1. `ovpn-key --init` to initialize current directory  
  or `ovpn-key --init some/dir` to create the working directory
2. edit the `ovpn-key.yml` (see [docs](#ca-variants-supported))
3. create the CA (once)  
  `ovpn-key --ca`
4. generate and sign a server certificate (once per server)  
  `ovpn-key --server --nopass`
5. generate and sign client certificates whenever needed  
  `ovpn-key --client alice`  
  `ovpn-key --client bob`
6. revoke a client certificate  
  `ovpn-key --revoke alice`

### Switching from Easy-RSA

To import an existing CA instead of creating a new one, place the following files in the working directory:

* `ca.crt`: CA certificate
* `ca.key`: CA private key
* `crl.pem`: if the existing CA has revoked certificates, preserve its CRL.
  Starting with a new CRL would lose the existing revocation information.

Skip the `--ca` step.

#### Certificate serial numbers

If the existing CA uses sequential integer serial numbers, initialize the `serial` file with the serial number of the latest issued certificate. For example, if the latest certificate has serial number `2`, run `echo -n 2 > serial`

If the existing CA uses random or non-sequential serial numbers (or serial numbers that cannot be represented as integers),
you can omit this step. `ovpn-key` will initialize the counter and start issuing certificates from `1`.

#### Revoking pre-existing certificates

Existing certificates remain valid and can continue to be used.

To revoke an existing certificate using `ovpn-key --revoke`, its `.crt` file must also be present in the working directory.
For example, to revoke `alice`, place `alice.crt` there.

### --server

You can have multiple servers with `--server name`.  
You can omit the name (`--server`) and it will be just `server.crt`.  

### --nopass

Don't encrypt `.key` files with a passphrase. It can be used with `--ca`, `--server`, `--client` or `--zip`.

You'll want to have your CA key encrypted. If `ovpn-key` is run just from the trunk of the OpenVPN server, you'll likely want server's key unencrypted. Client keys are advised to be encrypted if used interactively. Use a different passphrase for different keys.

### --revoke

This revokes the certificate, updates `crl.pem` and removes the corresponding `.crt` and `.key` files.

Make sure the updated `crl.pem` is available to the OpenVPN server and that its configuration includes  
`crl-verify crl.pem`

OpenVPN uses the CRL to reject revoked certificates during authentication.
Revoking a certificate does not necessarily terminate an already established VPN connection.

### --zip

Add client OpenVPN configuration with `.ovpn` extension to the directory.  
There should be only one. It should contain every setting except for `cert` and `key`.

Then you can use `ovpn-key --zip charlie` to generate a client certificate and pack it to ZIP file
that the end user can easily import in his VPN client without any modifications.
It does not package an existing certificate.

The file will be named `charlie.tblk.zip` (if you specified `charlie` as name)
and would be written in `zip_dir` (home directory by default).  
It will contain:

1. `ca.crt`
2. user's VPN configuration
3. user's certificate and key, latter being encrypted with a passphrase unless `--nopass` was used
4. `ta.key` if it exists

### Additional helpers

* `ovpn-key --static` generates a static unencrypted key: `ta.key`, intended to be used
   as `tls-crypt`/`tls-auth` pre-shared secret.
* `ovpn-key --dh` generates a `dh.pem` file.
   Its usage is discouraged in modern OpenVPN configurations in favor of ECDH.

### Configuration

It's just a single simple YAML file named [`ovpn-key.yml`](https://github.com/chillum/ovpn-key/blob/master/defaults/ovpn-key.yml).

ovpn-key also processes `~/.ovpn-key.yml` file, it has only one possible setting:
```yaml
cd: ~/some/path
```

This setting is used as a default directory if:
1. current directory does not have `ovpn-key.yml`
2. `--init` is not specified

If you specify the default directory, you don't need to travel to it every time you want to launch `ovpn-key`, i.e. you can sign and revoke certs without traveling to the directory with certs.

### CA variants supported

We still support the old RSA mode, but it's not recommended to use in new configurations,
NIST curves are recommended if you're starting afresh at the moment, unless you have a very legacy deployment.

1. OpenVPN 2.4+ supports NIST curves
2. RHEL 8+ supports NIST curves
3. Ubuntu 20+ supports NIST curves

Thus, we expect all current and even some EOL systems to support NIST curves that we use by default.

Example configurations:

#### NIST P-384, default since v1.0
```yaml
key_type: secp384r1
digest:   SHA384
```

#### NIST P-521, probably an overkill
```yaml
key_type: secp521r1
digest:   SHA512
```

#### RSA 3K, a compromise if you still require RSA
```yaml
#key_type: # commented out
key_size: 3072
digest:   SHA384
```

#### RSA 4K, the slowest
```yaml
#key_type: # commented out
key_size: 4096
digest:   SHA384
```

#### ML-DSA-87, post-quantum safe
```yaml
key_type: ML-DSA-87
#digest:  not used
```

### Configurations to avoid

1. You might have an old configuration that still uses the `2K RSA`, this will work, but we recommend to phase out those deployments,
as they're currently under NIST baseline.

2. `ed25519` and `secp256r1` can be used as a `key_type`, but also not recommended (don't satisfy CNSA 1.0 baseline).

3. `SHA256` and `AES128` are under CNSA 1.0 baseline, so also not advised.
