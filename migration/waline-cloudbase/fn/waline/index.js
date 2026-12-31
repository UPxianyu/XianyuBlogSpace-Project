"use strict";

const serverless = require("serverless-http");

module.exports.main = async (event, context) => {
  context.callbackWaitsForEmptyEventLoop = false;

  const entry = require("./app.js");
  let app = entry;

  if (entry && entry.tcbGetApp && typeof entry.tcbGetApp === "function") {
    app = await entry.tcbGetApp(event, context);
  }

  return serverless(app, {
    binary: [
      "application/javascript",
      "application/octet-stream",
      "application/xml",
      "font/eot",
      "font/opentype",
      "font/otf",
      "image/*",
      "video/*",
      "audio/*",
      "text/comma-separated-values",
      "text/css",
      "text/javascript",
      "text/plain",
      "text/xml",
    ],
  })(event, context);
};
