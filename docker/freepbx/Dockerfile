ARG FREEPBX_IMAGE=escomputers/freepbx:17-nofail2ban@sha256:34e65b7a0a02ad9da67315c12bcfd0368a89c3f6d185abf498ae8a48687f0daa
FROM ${FREEPBX_IMAGE}

COPY entrypoint.sh /usr/local/bin/freepbx-lab-entrypoint
RUN chmod 0755 /usr/local/bin/freepbx-lab-entrypoint

ENTRYPOINT ["/usr/local/bin/freepbx-lab-entrypoint"]
