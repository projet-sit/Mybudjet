const WebSocket = require('ws');
const env = require('../config/env');
const authService = require('./authService');

const PATH = '/api/v1/notifications/ws';
const MAX_CONNECTIONS_PER_USER = 4;
const connections = new Map();

function originAllowed(origin) {
  if (!origin) return true; // Native clients do not send Origin; they still require a bearer token.
  if (env.corsOrigin === '*') return true;
  return env.corsOrigin.split(',').map((value) => value.trim()).includes(origin);
}

function reject(socket, status, message) {
  if (socket.destroyed) return;
  socket.write(`HTTP/1.1 ${status} ${message}\r\nConnection: close\r\n\r\n`);
  socket.destroy();
}

function initialize(server) {
  const wss = new WebSocket.WebSocketServer({
    noServer: true,
    maxPayload: 1024,
    perMessageDeflate: false,
  });

  server.on('upgrade', async (request, socket, head) => {
    let pathname;
    try {
      pathname = new URL(request.url, 'http://localhost').pathname;
    } catch (_) {
      reject(socket, '400', 'Bad Request');
      return;
    }
    if (pathname !== PATH) return;
    if (!originAllowed(request.headers.origin)) {
      reject(socket, '403', 'Forbidden');
      return;
    }
    const tokenMatch = /^Bearer ([^\s]+)$/.exec(request.headers.authorization || '');
    if (!tokenMatch) {
      reject(socket, '401', 'Unauthorized');
      return;
    }

    let user;
    try {
      const decoded = authService.verifyAccessToken(tokenMatch[1]);
      user = await authService.getProfile(decoded.sub, decoded.sv ?? 0);
    } catch (_) {
      reject(socket, '401', 'Unauthorized');
      return;
    }

    const active = connections.get(user.id);
    if (active && active.size >= MAX_CONNECTIONS_PER_USER) {
      reject(socket, '429', 'Too Many Requests');
      return;
    }
    wss.handleUpgrade(request, socket, head, (webSocket) => {
      webSocket.userId = user.id;
      webSocket.isAlive = true;
      const userConnections = connections.get(user.id) || new Set();
      userConnections.add(webSocket);
      connections.set(user.id, userConnections);
      webSocket.on('pong', () => { webSocket.isAlive = true; });
      webSocket.on('message', (message) => {
        try {
          const event = JSON.parse(message.toString());
          if (event?.type === 'ping') {
            webSocket.send(JSON.stringify({ type: 'pong', at: new Date().toISOString() }));
          } else {
            webSocket.close(1008, 'Unsupported message');
          }
        } catch (_) {
          webSocket.close(1008, 'Invalid message');
        }
      });
      webSocket.on('close', () => removeConnection(webSocket));
      webSocket.on('error', () => removeConnection(webSocket));
      wss.emit('connection', webSocket, request);
    });
  });

  const heartbeat = setInterval(() => {
    for (const webSocket of wss.clients) {
      if (webSocket.isAlive === false) {
        webSocket.terminate();
        continue;
      }
      webSocket.isAlive = false;
      webSocket.ping();
    }
  }, 30000);
  heartbeat.unref();
  wss.on('close', () => clearInterval(heartbeat));
  return wss;
}

function removeConnection(webSocket) {
  const userConnections = connections.get(webSocket.userId);
  if (!userConnections) return;
  userConnections.delete(webSocket);
  if (userConnections.size === 0) connections.delete(webSocket.userId);
}

function publishMany(userId, notifications) {
  const userConnections = connections.get(userId);
  if (!userConnections || !notifications?.length) return;
  const payload = JSON.stringify({ type: 'notifications', notifications });
  for (const webSocket of userConnections) {
    if (webSocket.readyState !== WebSocket.OPEN) continue;
    try {
      webSocket.send(payload, (error) => {
        if (error) webSocket.terminate();
      });
    } catch (_) {
      webSocket.terminate();
    }
  }
}

module.exports = { initialize, publishMany };
