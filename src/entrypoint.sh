#!/bin/bash
set -e

NGINX_RESOLVER=${NGINX_RESOLVER:-$(awk '/^nameserver / { print $2; exit }' /etc/resolv.conf)}
export NGINX_RESOLVER

mkdir -p \
    /tmp/nginx/conf/conf.d \
    /tmp/nginx/logs \
    /tmp/nginx/client \
    /tmp/nginx/fastcgi \
    /tmp/nginx/proxy \
    /tmp/nginx/uwsgi \
    /tmp/nginx/scgi

# shellcheck disable=SC2016
envsubst '${NGINX_RESOLVER}' < /usr/local/openresty/nginx/conf/nginx.conf.template > /tmp/nginx/conf/nginx.conf
# shellcheck disable=SC2016
envsubst '${NGINX_RESOLVER}' < /etc/nginx/conf.d/oidc.conf.template > /tmp/nginx/conf/conf.d/oidc.conf

exec /usr/local/openresty/bin/openresty -c /tmp/nginx/conf/nginx.conf -g "daemon off;"
