#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 geometry;   // x: width, y: height, z: paintedWidth, w: paintedHeight
    vec4 tiltLight;  // x: tiltXRad, y: tiltYRad, z: lightAzimuthRad, w: lightElevationRad
    vec4 material;   // x: cornerRadius, y: intensity, z: roughness, w: dpr
};

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 extent = max(geometry.xy, vec2(1.0));
    vec2 artworkExtent = max(geometry.zw, vec2(1.0));
    float radius = min(material.x, min(artworkExtent.x, artworkExtent.y) * 0.5);

    vec2 localPos = (qt_TexCoord0 - 0.5) * extent;
    vec2 halfSize = artworkExtent * 0.5;
    vec2 corner = abs(localPos) - halfSize + radius;
    float dist = length(max(corner, vec2(0.0))) + min(max(corner.x, corner.y), 0.0) - radius;
    float aa = max(0.001, fwidth(dist));
    float mask = 1.0 - smoothstep(-aa * 1.15, -aa * 0.15, dist);
    if (mask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 cardUV = clamp(localPos / max(artworkExtent, vec2(1.0)) + 0.5, 0.0, 1.0);
    vec2 p = cardUV * 2.0 - 1.0;

    // Tilt-driven surface normal with subtle physical dome curvature so light sweeps naturally across the sleeve.
    float rx = tiltLight.x;
    float ry = tiltLight.y;
    vec3 baseN = normalize(vec3(sin(ry) * 1.35, -sin(rx) * 1.35, max(0.25, cos(rx) * cos(ry))));
    vec3 N = normalize(baseN + vec3(p.x * 0.24, p.y * 0.24, 0.0));

    // Simulated directional light vector from user-configurable azimuth & elevation.
    float az = tiltLight.z;
    float elev = clamp(tiltLight.w, 0.2, 1.45);
    vec3 L = normalize(vec3(cos(elev) * cos(az), cos(elev) * sin(az), sin(elev)));
    vec3 V = vec3(0.0, 0.0, 1.0);
    vec3 H = normalize(L + V);

    float roughness = clamp(material.z, 0.15, 1.0);
    float shininess = mix(44.0, 4.5, roughness);
    float ndh = max(dot(N, H), 0.0);
    float ndl = max(dot(N, L), 0.0);

    // Broad frosted specular band + soft directional sheen that intensifies with tilt.
    float tiltFactor = clamp(length(vec2(rx, ry)) * 4.2, 0.0, 1.0);
    float spec = pow(ndh, shininess) * mix(0.20, 1.15, tiltFactor);
    float diffuseSheen = pow(ndl, 2.0) * 0.11 * mix(0.35, 1.0, tiltFactor);

    // Fine static frosted micro-grain in device-pixel space (silky physical matte texture, no shimmer).
    vec2 devPx = floor(qt_TexCoord0 * extent * max(material.w, 1.0));
    float grain = hash12(devPx);
    float frostedMod = mix(1.0, 0.84 + 0.32 * grain, roughness * 0.78);

    // Delicate physical rim bevel highlight on light-facing edge.
    float rimBand = smoothstep(-2.4 - aa, -aa * 0.6, dist) * mask;
    vec2 edgeDir = normalize(localPos + vec2(0.0001));
    float rimLight = max(0.0, dot(edgeDir, normalize(L.xy + vec2(0.0001)))) * rimBand * 0.34;

    float intensity = clamp(material.y, 0.0, 1.0);
    float alpha = clamp((spec * frostedMod + diffuseSheen + rimLight) * intensity, 0.0, 0.58) * mask * qt_Opacity;
    vec3 sheenColor = mix(vec3(0.96, 0.97, 1.0), vec3(1.0, 0.985, 0.96), 0.25);
    fragColor = vec4(sheenColor * alpha, alpha);
}
