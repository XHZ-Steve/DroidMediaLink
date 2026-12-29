#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf {
 mat4 qt_Matrix;
 float qt_Opacity;
 vec2 extent;
 vec2 artworkExtent;
 float radius;
};
layout(binding=1) uniform sampler2D source;
void main(){
 vec2 halfSize=artworkExtent*.5;
 vec2 corner=abs((qt_TexCoord0-.5)*extent)-halfSize+radius;
 float distance=length(max(corner,vec2(0)))+min(max(corner.x,corner.y),0.)-radius;
 // Inset the analytic contour by ~1 screen pixel (via perspective-correct fwidth)
 // so the full [1 -> 0] AA ramp completes inside the tilted quad before GPU clipping.
 float aa=max(.001,fwidth(distance));
 fragColor=texture(source,qt_TexCoord0)*(1.-smoothstep(-aa*1.15,-aa*.15,distance))*qt_Opacity;
}
