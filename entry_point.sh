#! /bin/bash

set -e

export LDAP_ROOT="${LDAP_ROOT:-example.org}"
export LDAP_ADMIN_PWD="${LDAP_ADMIN_PWD:-admin}"
export LDAP_LDAPI_ALLOW_WRITE="${LDAP_LDAPI_ALLOW_WRITE:-no}"
export LDAP_RESTRICT_PWD_ATTR="${LDAP_RESTRICT_PWD_ATTR:-yes}"
export LDAP_DENY_ANON="${LDAP_DENY_ANON:-yes}"
export LDAP_PPOLICY="${LDAP_PPOLICY:-yes}"
export LDAP_SHA512_PWD_HASH="${LDAP_SHA512_PWD_HASH:-yes}"
export LDAP_TLS_CERT_FILE="${LDAP_TLS_CERT_FILE:-}"
export LDAP_TLS_KEY_FILE="${LDAP_TLS_KEY_FILE:-}"
export LDAP_TLS_CA_FILE="${LDAP_TLS_CA_FILE:-}"
export LDAP_TLS_VERIFY_CLIENTS="${LDAP_TLS_VERIFY_CLIENTS:-never}"
export LDAP_TLS_DH_PARAMS_FILE="${LDAP_TLS_DH_PARAMS_FILE:-}"
export LDAP_TLS_REQUIRE="${LDAP_TLS_REQUIRE:-no}"
export LDAP_PORT="${LDAP_PORT:-389}"
export LDAP_TLS_PORT="${LDAP_TLS_PORT:-636}"
export LDAP_USER_GROUP="${LDAP_USER_GROUP:-people}"
export LDAP_BINDUSER="${LDAP_BINDUSER:-binduser}"
export LDAP_BINDUSER_PWD="${LDAP_BINDUSER_PWD:-binduser}"
export TZ="${TZ:-UTC}"

create_ldap_directories() {
	if [ ! -d /var/lib/ldap ]; then
		mkdir -m 0700 /var/lib/ldap
	fi
	if [ ! -d /var/run/slapd ]; then
		mkdir -m 0755 /var/run/slapd
	fi
	update_permissions /var/lib/ldap
	update_permissions /var/run/slapd
}

update_permissions() {
	local dir
	dir="$1"
	if [ -d "$dir" ]; then
		[ -z "$SLAPD_USER" ] || chown -R -H "$SLAPD_USER" "$dir"
		[ -z "$SLAPD_GROUP" ] || chgrp -R -H "$SLAPD_GROUP" "$dir"
	fi
}


create_new_configuration() {
# Create a new configuration and directory

	# For the domain really.argh.org we create the basedn
	# dc=really,dc=argh,dc=org with the dc entry dc: really

	create_ldap_directories
	create_new_slapd_conf "$BASEDN"
	create_new_directory "$BASEDN" "$DC"

	# Put the right permissions on this directory.
	update_permissions /var/lib/ldap
}

create_new_slapd_conf() {
# Create the new slapd.d directory (configuration)
# Usage: create_new_slapd_conf <basedn>

	local initldif failed adminpass

	# Fetch configuration
	adminpass="$LDAP_ENCRYPTED_ADMIN_PASSWORD"

	echo -n "  Creating initial configuration... " >&2

	# Create the slapd.d directory.
	rm -rf ${SLAPD_CONF}/cn=config ${SLAPD_CONF}/cn=config.ldif
	mkdir -p ${SLAPD_CONF}
	initldif=`mktemp -t slapadd.XXXXXX`
	cat /usr/share/slapd/slapd.init.ldif > ${initldif}
	cat >> ${initldif} << EOF
# Enable pw-sha2 module
#
dn: cn=module,cn=config
cn: module
objectClass: olcModuleList
olcModulePath: /usr/lib/ldap
olcModuleLoad: pw-sha2.so
EOF

	# Change some defaults
	sed -i -e "s|@SUFFIX@|$BASEDN|g" ${initldif}
	sed -i -e "s|@PASSWORD@|$adminpass|g" ${initldif}

	capture_diagnostics slapadd -F "${SLAPD_CONF}" -b "cn=config" \
		-l "${initldif}" || failed=1
	if [ "$failed" ]; then
		cat <<-EOF
Loading the initial configuration from the ldif file (${init_ldif}) failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi

	update_permissions "${SLAPD_CONF}"
	rm -f "${initldif}"
	echo "done." >&2
}

create_new_directory() {
# Create a new directory. Takes the basedn and the dc value of that entry.
# Other information is extracted from debconf.
# Usage: create_new_directory <basedn> <dc>

	local organization adminpass

	organization="$LDAP_ORG"
	adminpass="$LDAP_ADMIN_PWD"

	echo -n "  Creating LDAP directory... " >&2

	initldif=`mktemp -t slapadd.XXXXXX`
	cat <<-EOF > "${initldif}"
		dn: $BASEDN
		objectClass: top
		objectClass: dcObject
		objectClass: organization
		o: $organization
		dc: $DC

	EOF

	capture_diagnostics slapadd -F "${SLAPD_CONF}" -b "${BASEDN}" \
		-l "${initldif}" || failed=1
	if [ "$failed" ]; then
		rm -f ${initldif}
		echo "failed." >&2
		cat <<-EOF
Loading the initial configuration from the ldif file (${init_ldif}) failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi

	rm -f ${initldif}
	echo "done." >&2
}

is_empty_dir() {
# Check if a path refers to a directory that is "empty" from the POV of slapd
# (i.e., contains no files except for an optional DB_CONFIG).
# Usage: if is_empty_dir "$dir"; then ... fi

	output=`find -H "$1" -mindepth 1 -maxdepth 1 -type f \! -name DB_CONFIG 2>/dev/null`
	if [ -n "$output" ]; then
		return 1
	else
		return 0
	fi
}

# ===== Global variables ================================================ {{{
#
# At some points we need to know which version we are upgrading from if
# any. More precisely we only care about the configuration and data we
# might have laying around. Some parts also want to know which mode the
# script is running in.

MODE="$1"		# install, upgrade, etc. - see debian-policy
OLD_VERSION="$2"
SLAPD_USER=openldap
SLAPD_GROUP=openldap
BASEDN="dc=`echo ${LDAP_ROOT} | sed 's/^\.//; s/\.$//; s/\./,dc=/g'`"
DC="`echo ${LDAP_ROOT} | sed 's/^\.//; s/\..*$//'`"

LDAP_ENCRYPTED_ADMIN_PASSWORD="$(echo -n $LDAP_ADMIN_PWD | slappasswd -o module-load=/usr/lib/ldap/pw-sha2.so -h {SHA512} -n -T /dev/stdin)"

# Source the init script configuration
# See example file debian/slapd.default for variables defined here
if [ -f "/etc/default/slapd" ]; then
	. /etc/default/slapd
fi

# Load the default location of the slapd config file
if [ -z "$SLAPD_CONF" ]; then
	if [ -f "/etc/ldap/slapd.conf" ] && \
		[ ! -e "/etc/ldap/slapd.d" ]
	then
		SLAPD_CONF="/etc/ldap/slapd.conf"
	else
		SLAPD_CONF="/etc/ldap/slapd.d"
	fi
fi

# ----- Handling diagnostic output ------------------------------------ {{{
#
# Often you want to run a program while you are showing progress
# information to the user. If the program you are running outputs some
# diagnostics it will mess up your screen.
#
# This is what the following functions are designed for. When running the
# program, use capture_diagnostics to store what the program outputs to
# stderr and use release_diagnostics to write out the captured output.

capture_diagnostics() {
# Run the command passed and capture the diagnostic output in a temporary
# file. You can dump that file using release_diagnostics.

	# Create the temporary file
	local tmpfile
	tmpfile=`mktemp`
	exec 7<>"$tmpfile"
	rm "$tmpfile"

	# Run the program and capture stderr. If the program fails the
	# function fails with the same status.
	"$@" 2>&7 || return $?
}

release_diagnostics() {
# Dump the diagnostic output captured via capture_diagnostics, optionally
# prefixing each line.
# Usage: release_diagnostics "prefix"

	{ exec < /dev/stdin ; sed -e "s/^/$1/" ; } <&7
}

# vim: set sw=8 foldmethod=marker:

# Automatically added by dh_installinit/13.14.1ubuntu5
if [ "$1" = "install" ] && [ -n "$2" ] && [ -e "/etc/init.d/slapd" ] ; then
	chmod +x "/etc/init.d/slapd" >/dev/null || true
fi
# End automatically added section
# Automatically added by dh_installinit/13.14.1ubuntu5
# End automatically added section

is_boolean_yes() {
    local -r bool="${1:-}"
    shopt -s nocasematch
    if [[ "$bool" = 1 || "$bool" =~ ^(yes|true)$ ]]; then
	    true
    else
	    false
    fi
}

allow_ldapi_write() {
	local tmpfile
	tmpfile=`mktemp`

	echo "dn: olcDatabase={1}mdb,cn=config
changetype: modify
replace: olcAccess
olcAccess: to *
  by dn.exact="gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth" manage
  by * break
" > $tmpfile
	capture_diagnostics ldapmodify -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
	    echo "failed." >&2
	    echo >&2
	    cat <<-EOF
	Enabling write permisssion via ldapi failed with the following
	error while running slapmodify:
EOF
	    release_diagnostics "    "
	    exit 1
	fi

	rm "$tmpfile"
}

restrict_userPassword_attr() {
	local tmpfile
	tmpfile=`mktemp`
	echo "dn: olcDatabase={1}mdb,cn=config
changetype: modify
replace: olcAccess
olcAccess: {0}to attrs=userPassword
  by self =w
  by anonymous auth
  by dn.base="gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth" manage
  by * auth
olcAccess: {1}to *
  by self write
  by dn.base="gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth" manage
  by users read" > "$tmpfile"
	capture_diagnostics ldapmodify -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
		cat <<-EOF
Restricting the field UserPassword failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi

	rm "$tmpfile"
}

deny_anon() {
	local tmpfile
	tmpfile=`mktemp`
	echo "dn: cn=config
changetype: modify
add: olcDisallows
olcDisallows: bind_anon

dn: cn=config
changetype: modify
add: olcRequires
olcRequires: authc

dn: olcDatabase={-1}frontend,cn=config
changetype: modify
add: olcRequires
olcRequires: authc" > "$tmpfile"
	capture_diagnostics ldapmodify -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
		cat <<-EOF
Disabling anonymous bind failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi

	rm "$tmpfile"
}
ppolicy() {
	local tmpfile
	tmpfile=`mktemp`
	echo "dn: cn=module,cn=config
cn: module
objectClass: olcModuleList
olcModulePath: /usr/lib/ldap
olcModuleLoad: ppolicy.so

dn: olcOverlay={0}ppolicy,olcDatabase={1}mdb,cn=config
objectClass: olcOverlayConfig
objectClass: olcPPolicyConfig
olcOverlay: {0}ppolicy
olcPPolicyDefault: cn=Standard Policy,ou=Policies,${BASEDN}
olcPPolicyHashCleartext: TRUE" > "$tmpfile"
	capture_diagnostics ldapadd -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
		cat <<-EOF
Applying standard policy failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi
	rm "$tmpfile"
}

ppolicy_attrs() {
	local tmpfile
	tmpfile=`mktemp`
	echo "dn: ou=Policies,${BASEDN}
objectClass: top
objectClass: organizationalUnit
ou: Policies

dn: cn=Standard Policy,ou=Policies,${BASEDN}
objectClass: top
objectClass: device
objectClass: pwdPolicy
cn: Standard Policy
pwdAttribute: userPassword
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
pwdSafeModify: FALSE" > "$tmpfile"
	capture_diagnostics ldapadd -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
		cat <<-EOF
Applying standard policy attributes failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi
	rm "$tmpfile"
}

sha512_pwd_hash() {
	local tmpfile
	tmpfile=`mktemp`
	echo "dn: olcDatabase={-1}frontend,cn=config
changetype: modify
replace: olcPasswordHash
olcPasswordHash: {SHA512}" > "$tmpfile"
	capture_diagnostics ldapmodify -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
		cat <<-EOF
Applying SHA2 password hash failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	fi
	rm "$tmpfile"
}

ldap_tls() {
    local tmpfile
    tmpfile=`mktemp`
    echo "dn: cn=config
changetype: modify
replace: olcTLSCACertificateFile
olcTLSCACertificateFile: $LDAP_TLS_CA_FILE
-
replace: olcTLSCertificateFile
olcTLSCertificateFile: $LDAP_TLS_CERT_FILE
-
replace: olcTLSCertificateKeyFile
olcTLSCertificateKeyFile: $LDAP_TLS_KEY_FILE
-
replace: olcTLSVerifyClient
olcTLSVerifyClient: $LDAP_TLS_VERIFY_CLIENTS" > "$tmpfile"
    if [[ -f "$LDAP_TLS_DH_PARAMS_FILE" ]]; then
	    echo "-
replace: olcTLSDHParamFile
olcTLSDHParamFile: $LDAP_TLS_DH_PARAMS_FILE" >> "$tmpfile"
    fi
    capture_diagnostics ldapmodify -Y EXTERNAL -H "ldapi:///" -f "$tmpfile" || failed=1
    if [ "$failed" ]; then
	cat <<-EOF
Applying TLS configuration failed with
the following error while running slapadd:
EOF
	release_diagnostics "    "
	exit 1
    fi

    if is_boolean_yes "$LDAP_TLS_REQUIRE"; then
	    echo "dn: cn=config
changetype: modify
replace: olcLocalSSF
olcLocalSSF: 128
-
replace: olcSecurity
olcSecurity: ssf=128" > "$tmpfile"
	    capture_diagnostics ldapmodify -Y EXTERNAL -H "ldapi:///" -f "$tmpfile" || failed=1
	    if [ "$failed" ]; then
		cat <<-EOF
TLS_REQUIRE failed with
the following error while running slapadd:
EOF
		release_diagnostics "    "
		exit 1
	    fi
	    rm "$tmpfile"
    fi
}

ldap_create_user_group() {
	tmpfile=`mktemp`
	echo "dn: ou=${LDAP_USER_GROUP},${BASEDN}
objectClass: organizationalUnit
ou: ${LDAP_USER_GROUP}" > $tmpfile
	capture_diagnostics ldapadd -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
	if [ "$failed" ]; then
	    cat <<-EOF
Creating user group failed with
the following error while running slapadd:
EOF
	    release_diagnostics "    "
	    exit 1
	fi

	if [ "$LDAP_BINDUSER" != "" ] && [ "$LDAP_BINDUSER_PWD" != "" ]; then
		echo "dn: cn=${LDAP_BINDUSER},ou=${LDAP_USER_GROUP},${BASEDN}
objectClass: top
objectClass: account
objectClass: posixAccount
objectClass: shadowAccount
cn: ${LDAP_BINDUSER}
uid: ${LDAP_BINDUSER}
uidNumber: 200
gidNumber: 200
homeDirectory: /home/${LDAP_BINDUSER}
loginShell: /bin/false
gecos: suser
userPassword: ${LDAP_BINDUSER_PWD}
shadowLastChange: -1
shadowMax: -1
shadowWarning: -1" > $tmpfile
		capture_diagnostics ldapadd -Y EXTERNAL -H ldapi:// -f "$tmpfile" || failed=1
		if [ "$failed" ]; then
		    cat <<-EOF
Creating binduser failed with
the following error while running slapadd:
EOF
		    release_diagnostics "    "
		    exit 1
		fi
	fi
	rm $tmpfile
}

ldaps=""
if [ ! -z "$LDAP_TLS_CA_FILE" ] && [ ! -z "$LDAP_TLS_CERT_FILE" ] && [ ! -z "$LDAP_TLS_KEY_FILE" ]; then
	if [ ! -f "$LDAP_TLS_CA_FILE" ]; then
		echo Cannot read certificate authority file: $LDAP_TLS_CA_FILE
		exit 1
	fi
	if [ ! -f "$LDAP_TLS_CERT_FILE" ]; then
		echo Cannot read certificate file: $LDAP_TLS_CERT_FILE
		exit 1
	fi
	if [ ! -f "$LDAP_TLS_KEY_FILE" ]; then
		echo Cannot read certificate key file: $LDAP_TLS_KEY_FILE
		exit 1
	fi
	ldaps="ldaps://:${LDAP_TLS_PORT}/"
fi
if [ ! -e "/var/lib/ldap" ] || is_empty_dir /var/lib/ldap; then
	create_new_configuration
	/usr/sbin/slapd -d256 -u $SLAPD_USER -h "ldapi:///" -F /etc/ldap/slapd.d &
	sleep 1

	if is_boolean_yes "$LDAP_LDAPI_ALLOW_WRITE"; then
		allow_ldapi_write
	fi
	if is_boolean_yes "$LDAP_RESTRICT_PWD_ATTR"; then
		restrict_userPassword_attr
	fi
	if is_boolean_yes "$LDAP_DENY_ANON"; then
		deny_anon
	fi
	if is_boolean_yes "$LDAP_PPOLICY"; then
		ppolicy
		ppolicy_attrs
	fi
	if is_boolean_yes "$LDAP_SHA512_PWD_HASH"; then
		sha512_pwd_hash
	fi
	if [ "$LDAP_USER_GROUP" != "" ]; then
		ldap_create_user_group
	fi

	# must be done at the end
	if [ "$ldaps" != "" ]; then
		ldap_tls
	fi

	echo restarting slapd
	kill %1
	wait
fi

update_permissions /var/lib/ldap
update_permissions /var/run/slapd
echo "$TZ" > /etc/timezone

exec /usr/sbin/slapd -d256 -u $SLAPD_USER -h "ldapi:/// ldap://:${LDAP_PORT}/ $ldaps" -F /etc/ldap/slapd.d
