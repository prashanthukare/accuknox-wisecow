# Wisecow in a container.
# The app is a bash script, so the image only needs bash, cowsay, fortune and netcat.
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        cowsay \
        fortune-mod \
        netcat-openbsd \
    && rm -rf /var/lib/apt/lists/*

# On Ubuntu, cowsay and fortune are installed in /usr/games, which is not on
# the default PATH for a non-login shell.
ENV PATH="/usr/games:${PATH}"

WORKDIR /app
COPY wisecow.sh .
RUN chmod +x wisecow.sh

EXPOSE 4499

CMD ["./wisecow.sh"]
