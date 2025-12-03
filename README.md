# krzysztofw7/docker-openldap

Latest release: 2.6.10 - [OpenLDAP 2.6.10](https://www.openldap.org/software/release/changes_lts.html) | [Docker Hub](https://hub.docker.com/r/krzysztofw7/docker-openldap) 

**A docker image to run OpenLDAP based on the latest Ubuntu image.**

> OpenLDAP website : [www.openldap.org](https://www.openldap.org/)

This OpenLDAP Docker repository is specifically designed to provide a secure, robust implementation of the Lightweight Directory Access Protocol (LDAP) for managing user and group data. Built with best security practices in mind, it features:

- TLS/SSL Support: Ensures secure communication between clients and the OpenLDAP server by encrypting data transmissions.
- Secure Default Configurations: Optimized settings to minimize security vulnerabilities out of the box such as: SHA2 password hashing by default, anonymous bind disabled by default, enhanced user password policy and rectricted access to the users' hashed passwords.
- Regular Updates: Based on the latest Ubuntu image in order to address security vulnerabilities promptly.

Ideal for organizations that prioritize data security and need a reliable way to manage directory services, this repository offers an easy-to-deploy, secure alternative for modern applications.

- [Contributing](#contributing)
- [Quick Start](#quick-start)
	- [Run the server](#run-the-server)
	- [TLS](#tls)
- [Environment Variables](#environment-variables)
- [docker-compose](#docker-compose)

## Contributing

If you find this image helpful, here are a few ways you can support the project:
- Submit a pull request with your awesome new features or bug fixes.
- Support ongoing development by starring the repository!

## Quick Start

### Run the server

Run OpenLDAP docker image with data persistence and default TCP ports:

```sh
docker run --name my-openldap-container --detach \
-p 389:389 -p 636:636 \
-v openldap/data:/var/lib/ldap \
-v openldap/slapd.d:/etc/ldap/slapd.d krzysztofw7/docker-openldap:2.6.10
```

### TLS

You can set your custom certificate, by mounting a directory containing those files to **/etc/certs/** and adjust their name with the following environment variables:

```sh
docker run \
       -e LDAP_TLS_CERT_FILE=<path to cert file> \
       -e LDAP_TLS_KEY_FILE=<path to key file> \
       -e LDAP_TLS_CA_FILE=<path to CA file> \
       -e LDAP_TLS_REQUIRE=yes \
       -v openldap/data:/var/lib/ldap \
       -v openldap/slapd.d:/etc/ldap/slapd.d \
       -v openldap/certs:/etc/certs \
       --detach krzysztofw7/docker-openldap:2.6.10
```

## Environment Variables

General container configuration:
- **LDAP_ROOT**: Organisation root name. Defaults to `example.org`.
- **LDAP_ADMIN_PWD**: Ldap admin password. Defaults to `admin`.
- **LDAP_LDAPI_ALLOW_WRITE**: Allow to perform write operations using the LDAPI protocol. Defaults to `no`.
- **LDAP_RESTRICT_PWD_ATTR**: Restrict the userPassword attribute. Do not show the hashed passwords when searching the database by non admin users. Defaults to `yes`.
- **LDAP_DENY_ANON**: Do not allow anonymous binds. Defaults to `yes`.
- **LDAP_PPOLICY**: Apply basic password policy. Defaults to `yes`.
  This standard password policy is applied by default:

        pwdCheckQuality: 1
        pwdMinAge: 0
        pwdMaxAge: 1068
        pwdMinLength: 12
        pwdInHistory: 5
        pwdMaxFailure: 3
        pwdFailureCountInterval: 120
        pwdLockout: TRUE
        pwdLockoutDuration: 15
        pwdAllowUserChange: TRUE
        pwdExpireWarning: 10
        pwdGraceAuthNLimit: 3
        pwdMustChange: FALSE
        pwdSafeModify: FALSE

- **LDAP_SHA512_PWD_HASH**: Use SHA2 as default password hashing. Defaults to `yes`.
- **LDAP_TLS_CERT_FILE**: TLS certificate file path.
- **LDAP_TLS_KEY_FILE**: TLS certificate private key file path.
- **LDAP_TLS_CA_FILE**: TLS CA certificate file path.
- **LDAP_TLS_VERIFY_CLIENTS**: TLS verify client certificates. Defaults to `no`.

        Help: https://www.openldap.org/doc/admin26/tls.html

- **LDAP_TLS_DH_PARAMS_FILE**: TLS certificate DH param file path.
- **LDAP_TLS_REQUIRE**: Enforce TLS except LDAPI connections. Defaults to `no`.
- **LDAP_PORT**: TCP port to listen to. Defaults to `389`.
- **LDAP_TLS_PORT**: TLS TCP port to listen to. Defaults to `636`.
- **LDAP_USER_GROUP**: Create a user group. Defaults to `people`.
- **LDAP_BINDUSER**: Create a binduser used to bind to the LDAP server. Defaults to `binduser`.
- **LDAP_BINDUSER_PWD**: binduser password. Defaults to `binduser`.

## docker-compose

Here is an example of a docker-compose.yaml file that you can customize for use with this image:

```sh
version: "3.3"

services:
  openldap:
    restart: always
    image: krzysztofw7/docker-openldap:2.6.10
    ports:
      - "389:389"
      - "636:636"
    environment:
      - LDAP_TLS_CERT_FILE=/etc/certs/cert.pem
      - LDAP_TLS_CA_FILE=/etc/certs/fullchain.pem
      - LDAP_TLS_KEY_FILE=/etc/certs/privkey.pem
      - LDAP_TLS_DH_PARAMS_FILE=/etc/certs/dhparam.pem
      - LDAP_LDAPI_ALLOW_WRITE=yes
      - LDAP_ROOT=example.org
      - LDAP_ADMIN_PWD=admin
      - LDAP_BINDUSER=binduser
      - LDAP_BINDUSER_PWD=binduser
    volumes:
      - openldap/slapd.d:/etc/ldap/slapd.d
      - openldap/data:/var/lib/ldap
      - openldap/certs:/etc/certs/
```
