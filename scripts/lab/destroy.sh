#!/bin/sh

# Destory lab instances
INSTANCES="dev registry nfs k8s-cp-01 k8s-w-01 k8s-w-02 lb"

for instance in $INSTANCES

do
  echo "Stopping $instance"
  incus stop $instance
  echo "Removing $instance"
  incus delete $instance
done

incus profile delete k8s \
  && incus profile delete haproxy \
  && incus profile delete base \
  && incus image delete base \
  && incus network delete incusbr0 \
  && incus storage delete default
sudo -A rm /etc/sysctl.d/99-ksp.conf

if [ -d ~/.kube ]; then rm -r ~/.kube; fi
