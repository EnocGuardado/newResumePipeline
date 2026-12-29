function handler(event) {
  var request = event.request;
  if (request.headers.host.value === "www.enocguardado.com") {
    return {
      statusCode: 301,
      statusDescription: "Moved Permanently",
      headers: { location: { value: "https://enocguardado.com" + request.uri } }
    };
  }
  return request;
}