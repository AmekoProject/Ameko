// Version header will be injected by the shader loader based on the OpenGL version provided by the platform.
#ifdef GL_ES
precision highp float;
precision highp int;
#endif

in vec3 aPosition;
in vec2 aTexCoord;

out vec2 texCoord;

uniform bool uFlipY;

void main(void)
{
    texCoord = aTexCoord;

    if (uFlipY)
        texCoord.y = 1.0 - texCoord.y;

    gl_Position = vec4(aPosition, 1.0);
}