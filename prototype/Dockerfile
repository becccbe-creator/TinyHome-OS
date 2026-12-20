# Build 0.1: userspace experiment only. Not a Lenovo boot image.
FROM alpine:3.25
RUN apk add --no-cache ca-certificates iproute2
COPY prototype/inspect-android.sh /usr/local/bin/tinyhome-inspect-android
COPY prototype/smoke-test.sh /usr/local/bin/tinyhome-smoke-test
RUN chmod 0755 /usr/local/bin/tinyhome-*
LABEL org.opencontainers.image.title="TinyHome OS userspace prototype" org.opencontainers.image.version="0.1"
CMD ["/usr/local/bin/tinyhome-smoke-test"]
