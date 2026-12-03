FROM node:20-alpine AS build

# argon2 compiles a native addon on Alpine when no prebuilt binary is available.
RUN apk add --no-cache python3 make g++

ENV NODE_ENV=production

WORKDIR /app

# Dépendances (package-lock.json requis pour reproductibilité)
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

FROM node:20-alpine

ENV NODE_ENV=production

RUN apk add --no-cache libstdc++

WORKDIR /app

COPY --from=build /app/node_modules ./node_modules
COPY package.json ./

# Code source
COPY src ./src

EXPOSE 3000

# Neon peut prendre quelques secondes à réveiller un compute suspendu.
# Le délai élargi ne s'applique qu'à la migration de démarrage.
CMD ["sh", "-c", "DB_CONNECTION_TIMEOUT_MS=30000 node src/database/migrate.js && node src/server.js"]
