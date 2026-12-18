#!/bin/bash

REPO=https://raw.githubusercontent.com/francescobarbarulo/kubernetes-starter-pack/main
PREFIX=scripts/lab

# Set nf_conntrack_max kernel parameter

# kube-proxy default parameters (https://kubernetes.io/docs/reference/command-line-tools-reference/kube-proxy/)
CONNTRACK_MAX_PER_CORE=32768
CONNTRACK_MIN=131072

# kubeproxy expects to have set nf_conntrack_max to nproc*CONNTRACK_MAX_PER_CORE if greater then conntrack_min
CONNTRACK_MAX=$(($(nproc)*$CONNTRACK_MAX_PER_CORE))
if [ $CONNTRACK_MAX -lt $CONNTRACK_MIN ]; then
  CONNTRACK_MAX=$CONNTRACK_MIN
fi

modprobe nf_conntrack
cat /etc/modules | grep nf_conntrack > /dev/null || echo nf_conntrack >> /etc/modules

cat > /etc/sysctl.d/99-ksp.conf <<EOF
net.netfilter.nf_conntrack_max=$CONNTRACK_MAX
vm.overcommit_memory=1
kernel.panic=10
kernel.panic_on_oops=1
EOF
sysctl -p /etc/sysctl.d/99-ksp.conf > /dev/null

# Init Incus
curl -sL $REPO/$PREFIX/incus-config | incus admin init --preseed

# Create base profile
incus profile list | grep -qo base || incus profile create base
curl -sL $REPO/$PREFIX/incus-base-profile | incus profile edit base

incus init images:ubuntu/jammy/cloud default --profile base
incus start default

# Wait for init
incus exec default -- cloud-init status --wait
# Disable cloud-init
#incus exec default -- touch /etc/cloud/cloud-init.disabled
incus stop default

# Create base image
incus publish default local: --alias base
incus delete default

# Create k8s profile
incus profile list | grep -qo k8s || incus profile create k8s
curl -sL $REPO/$PREFIX/incus-k8s-profile | incus profile edit k8s

# Create lab instances
INSTANCES="dev:172.30.10.10 registry:172.30.10.11 nfs:172.30.10.12 k8s-cp-01:172.30.10.20 k8s-w-01:172.30.10.21 k8s-w-02:172.30.10.22"

for instance in $INSTANCES

do
  name=$(echo $instance | cut -d ":" -f 1)
  ipv4_addr=$(echo $instance | cut -d ":" -f 2)
  incus init local:base $name -d eth0,ipv4.address=$ipv4_addr --profile k8s
  incus start $name
done

# Create haproxy profile
incus profile list | grep -qo haproxy || incus profile create haproxy 
curl -sL $REPO/$PREFIX/incus-haproxy-profile | incus profile edit haproxy

# Create Load Balancer instance
incus init local:base lb -d eth0,ipv4.address=172.30.10.25 --profile haproxy
incus start lb
# Wait for init
incus exec lb -- cloud-init status --wait

# Include config file for haproxy
curl -sL $REPO/$PREFIX/haproxy.cfg | incus file push - lb/etc/haproxy/haproxy.cfg

# Restart haproxy service
incus exec lb -- systemctl restart haproxy

