// SPDX-License-Identifier: GPL-3.0-only

using System;
using System.Diagnostics.CodeAnalysis;
using System.Numerics;
using System.Threading;
using Ameko.DataModels.OpenGl;
using Avalonia;
using Avalonia.Controls;
using Avalonia.OpenGL;
using Avalonia.OpenGL.Controls;
using Avalonia.Threading;
using Holo;
using Holo.Media.Providers;
using Silk.NET.OpenGLES;
using OpenGlException = Ameko.DataModels.OpenGl.OpenGlException;
using Shader = Ameko.DataModels.OpenGl.Shader;
using Texture = Ameko.DataModels.OpenGl.Texture;

namespace Ameko.Views.Controls;

public class SilkRenderer : OpenGlControlBase
{
    public static readonly StyledProperty<MediaController?> MediaControllerProperty =
        AvaloniaProperty.Register<SilkRenderer, MediaController?>(nameof(MediaController));

    public MediaController? MediaController
    {
        get => GetValue(MediaControllerProperty);
        set => SetValue(MediaControllerProperty, value);
    }

    [MemberNotNullWhen(true, nameof(_gl))]
    [MemberNotNullWhen(true, nameof(_vboV))]
    [MemberNotNullWhen(true, nameof(_eboV))]
    [MemberNotNullWhen(true, nameof(_vaoV))]
    [MemberNotNullWhen(true, nameof(_vboS))]
    [MemberNotNullWhen(true, nameof(_vaoS))]
    [MemberNotNullWhen(true, nameof(_shader))]
    [MemberNotNullWhen(true, nameof(_textureV))]
    [MemberNotNullWhen(true, nameof(_textureS))]
    private new bool IsInitialized { get; set; }

    private GL? _gl;
    private BufferObject<float>? _vboV;
    private BufferObject<uint>? _eboV;
    private VertexArrayObject<float, uint>? _vaoV;
    private BufferObject<float>? _vboS;
    private VertexArrayObject<float, uint>? _vaoS;
    private Shader? _shader;
    private Texture? _textureV;
    private Texture? _textureS;

    private float[] _subtitleVertices = [];
    private double _scaleFactor = 1.0d;

    // csharpier-ignore
    private static readonly float[] Vertices =
    [
        // Position         Texture coords
         1.0f,  1.0f, 0.0f, 1.0f, 1.0f, // top right
         1.0f, -1.0f, 0.0f, 1.0f, 0.0f, // bottom right
        -1.0f, -1.0f, 0.0f, 0.0f, 0.0f, // bottom left
        -1.0f,  1.0f, 0.0f, 0.0f, 1.0f  // top left
    ];

    // csharpier-ignore
    private static readonly uint[] Indices =
    [
        0, 1, 3,  // first triangle
        1, 2, 3   // second triangle
    ];

    protected override void OnOpenGlInit(GlInterface gl)
    {
        base.OnOpenGlInit(gl);
        _gl = GL.GetApi(gl.GetProcAddress);
        IsInitialized = true;

        _scaleFactor = TopLevel.GetTopLevel(this)?.RenderScaling ?? 1.0d;
        MediaController?.ScreenScaleFactor = _scaleFactor;

        // Determine and configure the maximum allowed texture size
        _gl.GetInteger(GLEnum.MaxTextureSize, out var maxTextureSize);
        var atlasMaxSize = 1;
        while (atlasMaxSize <= maxTextureSize / 2)
            atlasMaxSize *= 2;
        MediaController?.SetMaximumTextureSize(atlasMaxSize);

        // Set up the shader program
        _shader = new Shader(
            _gl,
            gl.ContextInfo.Version,
            new Uri("avares://Ameko/Assets/Shaders/main.vert"),
            new Uri("avares://Ameko/Assets/Shaders/main.frag")
        );

        // Fetch locations from the shader
        var vertexLocation = _shader.GetAttribLocation("aPosition");
        var texCoordLocation = _shader.GetAttribLocation("aTexCoord");

        // Video buffers
        _eboV = new BufferObject<uint>(_gl, Indices, BufferTargetARB.ElementArrayBuffer);
        _vboV = new BufferObject<float>(_gl, Vertices, BufferTargetARB.ArrayBuffer);
        _vaoV = new VertexArrayObject<float, uint>(_gl, _vboV, _eboV);

        // Subtitle buffers
        _vboS = new BufferObject<float>(
            _gl,
            Span<float>.Empty,
            BufferTargetARB.ArrayBuffer,
            BufferUsageARB.DynamicDraw
        );
        _vaoS = new VertexArrayObject<float, uint>(_gl, _vboS);

        // Configure the VAOs

        _vaoV.Bind();
        _vboV.Bind();
        _eboV.Bind();
        _vaoV.VertexAttributePointer(vertexLocation, 3, VertexAttribPointerType.Float, 5, 0); // Position
        _vaoV.VertexAttributePointer(texCoordLocation, 2, VertexAttribPointerType.Float, 5, 3); // Texture coords

        _vaoS.Bind();
        _vboS.Bind();
        _vaoS.VertexAttributePointer(vertexLocation, 3, VertexAttribPointerType.Float, 5, 0); // Position
        _vaoS.VertexAttributePointer(texCoordLocation, 2, VertexAttribPointerType.Float, 5, 3); // Texture coords

        // Create textures
        _textureV = new Texture(_gl, true);
        _textureS = new Texture(_gl, false);
    }

    protected override void OnOpenGlDeinit(GlInterface gl)
    {
        if (!IsInitialized)
            throw new OpenGlException("OpenGL is not initialized.");

        _vboV.Dispose();
        _eboV.Dispose();
        _vaoV.Dispose();
        _vboS.Dispose();
        _vaoS.Dispose();
        _shader.Dispose();
        _textureV.Dispose();
        _textureS.Dispose();
        base.OnOpenGlDeinit(gl);
        IsInitialized = false;
    }

    protected override unsafe void OnOpenGlRender(GlInterface gl, int fb)
    {
        if (!IsInitialized)
            throw new OpenGlException("OpenGL is not initialized.");

        if (MediaController is null || !MediaController.IsVideoLoaded)
        {
            _gl.ClearColor(0.2f, 0.3f, 0.3f, 1.0f);
            _gl.Clear(ClearBufferMask.ColorBufferBit);
            _gl.Viewport(0, 0, (uint)Bounds.Width, (uint)Bounds.Height);
            return;
        }

        // Viewport size
        var vpWidth = (uint)(Bounds.Width * _scaleFactor);
        var vpHeight = (uint)(Bounds.Height * _scaleFactor);
        _gl.Viewport(0, 0, vpWidth, vpHeight);
        _gl.ClearColor(0.2f, 0.3f, 0.3f, 1.0f);
        _gl.Clear(ClearBufferMask.ColorBufferBit);

        var frame = MediaController.GetCurrentFrame();

        try
        {
            var videoWidth = (uint)frame->VideoFrame->Width;
            var videoHeight = (uint)frame->VideoFrame->Height;

            var subtitleFrame = frame->SubtitleFrame;
            var atlas = &subtitleFrame->Atlas;

            _shader.Use();

            _textureV.Bind(TextureUnit.Texture0);
            _textureV.SetTexture(videoWidth, videoHeight, frame->VideoFrame->Data);
            OpenGlException.ThrowIfError(_gl);

            if (atlas->RegionCount > 0)
            {
                _textureS.Bind(TextureUnit.Texture1);
                _textureS.SetTextureR8(
                    (uint)atlas->Width,
                    (uint)atlas->Height,
                    (uint)atlas->UsedWidth,
                    (uint)atlas->UsedHeight,
                    (uint)atlas->Pitch,
                    atlas->Data
                );
                OpenGlException.ThrowIfError(_gl);

                BuildSubtitleVertices(subtitleFrame, atlas);
                var floatCount = atlas->RegionCount * 30;
                _vboS.SetData(_subtitleVertices.AsSpan(0, floatCount));
                OpenGlException.ThrowIfError(_gl);
            }

            // Ensure the texture uploads are complete before proceeding if there will be no subsequent render request
            if (!MediaController.IsVideoPlaying)
                _gl.Finish();

            // Render pass 1 - video
            _gl.Disable(EnableCap.Blend);
            _vaoV.Bind();

            _shader.SetUniform("texture0", 0);
            _shader.SetUniform("texture1", 1);
            _shader.SetUniform("uPass", 0);
            _shader.SetUniform("uFlipY", 1);

            _gl.DrawElements(
                PrimitiveType.Triangles,
                (uint)Indices.Length,
                DrawElementsType.UnsignedInt,
                null
            );
            OpenGlException.ThrowIfError(_gl);

            // Render pass 2 - subtitles
            if (atlas->RegionCount <= 0)
                return;

            _gl.Enable(EnableCap.Blend);
            _vaoS.Bind();

            _shader.SetUniform("uPass", 1);
            _shader.SetUniform("uFlipY", 0);

            _gl.BlendFuncSeparate(
                BlendingFactor.SrcAlpha,
                BlendingFactor.OneMinusSrcAlpha,
                BlendingFactor.One,
                BlendingFactor.OneMinusSrcAlpha
            );

            // Draw texture atlas regions
            for (var i = 0; i < atlas->RegionCount; i++)
            {
                var region = atlas->Regions[i];

                var color = region.Color;
                var r = ((color >> 24) & 0xFF) / 255.0f;
                var g = ((color >> 16) & 0xFF) / 255.0f;
                var b = ((color >> 8) & 0xFF) / 255.0f;
                var a = (255 - (color & 0xFF)) / 255.0f;

                _shader.SetUniform("uColor", new Vector4(r, g, b, a));
                _gl.DrawArrays(PrimitiveType.Triangles, i * 6, 6);
                OpenGlException.ThrowIfError(_gl);
            }

            _gl.Disable(EnableCap.Blend);
        }
        finally
        {
            Interlocked.Decrement(ref frame->Refcount);
        }
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        MediaController?.FrameReady += OnFrameReady;
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnDetachedFromVisualTree(e);
        MediaController?.FrameReady -= OnFrameReady;
    }

    private void OnFrameReady()
    {
        Dispatcher.UIThread.Post(RequestNextFrameRendering, DispatcherPriority.Render);
    }

    /// <summary>
    /// Helper method to build the <see cref="_subtitleVertices"/>
    /// </summary>
    /// <param name="subtitleFrame">Subtitle frame to build for</param>
    /// <param name="atlas">Texture atlas to build for</param>
    private unsafe void BuildSubtitleVertices(SubtitleFrame* subtitleFrame, TextureAtlas* atlas)
    {
        var regionCount = atlas->RegionCount;
        var required = regionCount * 30;

        if (_subtitleVertices.Length < required)
        {
            Array.Resize(
                ref _subtitleVertices,
                Math.Max(required, Math.Max(64, _subtitleVertices.Length * 2))
            );
        }

        var vertices = _subtitleVertices.AsSpan(0, required);

        var frameWidth = subtitleFrame->Width;
        var frameHeight = subtitleFrame->Height;

        for (var i = 0; i < regionCount; i++)
        {
            var region = atlas->Regions[i];

            // Destination coordinates in normalized device coordinates.
            var left = 2.0f * region.DstX / frameWidth - 1.0f;
            var right = 2.0f * (region.DstX + region.Width) / frameWidth - 1.0f;

            var top = 1.0f - 2.0f * region.DstY / frameHeight;
            var bottom = 1.0f - 2.0f * (region.DstY + region.Height) / frameHeight;

            // Texture coordinates within the atlas.
            var u0 = (float)region.AtlasX / atlas->Width;
            var v0 = (float)region.AtlasY / atlas->Height;

            var u1 = (float)(region.AtlasX + region.Width) / atlas->Width;
            var v1 = (float)(region.AtlasY + region.Height) / atlas->Height;

            var offset = i * 30;

            // First triangle.
            WriteVertex(vertices, ref offset, right, top, u1, v0);
            WriteVertex(vertices, ref offset, right, bottom, u1, v1);
            WriteVertex(vertices, ref offset, left, bottom, u0, v1);

            // Second triangle.
            WriteVertex(vertices, ref offset, right, top, u1, v0);
            WriteVertex(vertices, ref offset, left, bottom, u0, v1);
            WriteVertex(vertices, ref offset, left, top, u0, v0);
        }
        return;

        static void WriteVertex(
            Span<float> vertices,
            ref int offset,
            float x,
            float y,
            float u,
            float v
        )
        {
            vertices[offset++] = x;
            vertices[offset++] = y;
            vertices[offset++] = 0.0f;
            vertices[offset++] = u;
            vertices[offset++] = v;
        }
    }
}
