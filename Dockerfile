FROM ubuntu:25.10

RUN apt-get update && apt dist-upgrade -y && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends tzdata slapd ldap-utils ca-certificates

RUN echo "LANG=en_US.UTF-8" > /etc/default/locale

RUN apt-get clean && rm -rf /var/cache/apt/archives/*.deb && rm -rf /var/lib/apt/lists/*; DEBIAN_FRONTEND=noninteractive apt-get remove -y --allow-remove-essential bash

RUN echo "Europe/Paris" > /etc/timezone
ENV TZ=Europe/Paris

RUN mkdir -p /var/run/slapd
RUN rm -rf /etc/ldap/slapd.d/* /var/lib/ldap/*

COPY entry_point.sh /

RUN usermod -u 1001 openldap

EXPOSE 389 636

CMD ["/entry_point.sh"]
