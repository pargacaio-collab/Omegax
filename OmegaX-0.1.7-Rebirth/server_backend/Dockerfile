FROM node:24-alpine
ENV NODE_ENV=production
WORKDIR /app
COPY --chmod=0644 package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund && npm cache clean --force
COPY --chmod=0644 *.mjs *.json ./
USER node
EXPOSE 8080
CMD ["node", "server.mjs"]
