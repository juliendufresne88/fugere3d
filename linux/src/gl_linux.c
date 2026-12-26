#include "gl_linux.h"

#include <stdio.h>

PFNGLCREATESHADERPROC bf_glCreateShader;
PFNGLSHADERSOURCEPROC bf_glShaderSource;
PFNGLCOMPILESHADERPROC bf_glCompileShader;
PFNGLGETSHADERIVPROC bf_glGetShaderiv;
PFNGLGETSHADERINFOLOGPROC bf_glGetShaderInfoLog;
PFNGLCREATEPROGRAMPROC bf_glCreateProgram;
PFNGLATTACHSHADERPROC bf_glAttachShader;
PFNGLLINKPROGRAMPROC bf_glLinkProgram;
PFNGLGETPROGRAMIVPROC bf_glGetProgramiv;
PFNGLGETPROGRAMINFOLOGPROC bf_glGetProgramInfoLog;
PFNGLUSEPROGRAMPROC bf_glUseProgram;
PFNGLGETUNIFORMLOCATIONPROC bf_glGetUniformLocation;
PFNGLUNIFORMMATRIX4FVPROC bf_glUniformMatrix4fv;
PFNGLUNIFORM4FVPROC bf_glUniform4fv;
PFNGLUNIFORM1IPROC bf_glUniform1i;
PFNGLUNIFORM2FPROC bf_glUniform2f;
PFNGLGENVERTEXARRAYSPROC bf_glGenVertexArrays;
PFNGLBINDVERTEXARRAYPROC bf_glBindVertexArray;
PFNGLGENBUFFERSPROC bf_glGenBuffers;
PFNGLBINDBUFFERPROC bf_glBindBuffer;
PFNGLBUFFERDATAPROC bf_glBufferData;
PFNGLBUFFERSUBDATAPROC bf_glBufferSubData;
PFNGLVERTEXATTRIBPOINTERPROC bf_glVertexAttribPointer;
PFNGLENABLEVERTEXATTRIBARRAYPROC bf_glEnableVertexAttribArray;
PFNGLDELETEBUFFERSPROC bf_glDeleteBuffers;
PFNGLDELETEVERTEXARRAYSPROC bf_glDeleteVertexArrays;
PFNGLDELETEPROGRAMPROC bf_glDeleteProgram;
PFNGLDELETESHADERPROC bf_glDeleteShader;
PFNGLACTIVETEXTUREPROC bf_glActiveTexture;

static void (*p_glViewport)(GLint, GLint, GLsizei, GLsizei);
static void (*p_glClearColor)(GLfloat, GLfloat, GLfloat, GLfloat);
static void (*p_glClear)(GLbitfield);
static void (*p_glEnable)(GLenum);
static void (*p_glDisable)(GLenum);
static void (*p_glDepthMask)(GLboolean);
static void (*p_glDepthFunc)(GLenum);
static void (*p_glBlendFunc)(GLenum, GLenum);
static void (*p_glCullFace)(GLenum);
static void (*p_glFrontFace)(GLenum);
static void (*p_glDrawArrays)(GLenum, GLint, GLsizei);
static void (*p_glGenTextures)(GLsizei, GLuint *);
static void (*p_glBindTexture)(GLenum, GLuint);
static void (*p_glTexImage2D)(GLenum, GLint, GLint, GLsizei, GLsizei, GLint, GLenum, GLenum, const void *);
static void (*p_glTexParameteri)(GLenum, GLenum, GLint);
static void (*p_glPixelStorei)(GLenum, GLint);
static void (*p_glDeleteTextures)(GLsizei, const GLuint *);
static void (*p_glReadPixels)(GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, void *);
static const GLubyte *(*p_glGetString)(GLenum);

#define LOAD(dst, name) do { dst = SDL_GL_GetProcAddress(name); if (!dst) { fprintf(stderr, "GL manquant : %s\n", name); ok = 0; } } while (0)

int bf_gl_load(void) {
    int ok = 1;
    LOAD(bf_glCreateShader, "glCreateShader");
    LOAD(bf_glShaderSource, "glShaderSource");
    LOAD(bf_glCompileShader, "glCompileShader");
    LOAD(bf_glGetShaderiv, "glGetShaderiv");
    LOAD(bf_glGetShaderInfoLog, "glGetShaderInfoLog");
    LOAD(bf_glCreateProgram, "glCreateProgram");
    LOAD(bf_glAttachShader, "glAttachShader");
    LOAD(bf_glLinkProgram, "glLinkProgram");
    LOAD(bf_glGetProgramiv, "glGetProgramiv");
    LOAD(bf_glGetProgramInfoLog, "glGetProgramInfoLog");
    LOAD(bf_glUseProgram, "glUseProgram");
    LOAD(bf_glGetUniformLocation, "glGetUniformLocation");
    LOAD(bf_glUniformMatrix4fv, "glUniformMatrix4fv");
    LOAD(bf_glUniform4fv, "glUniform4fv");
    LOAD(bf_glUniform1i, "glUniform1i");
    LOAD(bf_glUniform2f, "glUniform2f");
    LOAD(bf_glGenVertexArrays, "glGenVertexArrays");
    LOAD(bf_glBindVertexArray, "glBindVertexArray");
    LOAD(bf_glGenBuffers, "glGenBuffers");
    LOAD(bf_glBindBuffer, "glBindBuffer");
    LOAD(bf_glBufferData, "glBufferData");
    LOAD(bf_glBufferSubData, "glBufferSubData");
    LOAD(bf_glVertexAttribPointer, "glVertexAttribPointer");
    LOAD(bf_glEnableVertexAttribArray, "glEnableVertexAttribArray");
    LOAD(bf_glDeleteBuffers, "glDeleteBuffers");
    LOAD(bf_glDeleteVertexArrays, "glDeleteVertexArrays");
    LOAD(bf_glDeleteProgram, "glDeleteProgram");
    LOAD(bf_glDeleteShader, "glDeleteShader");
    LOAD(bf_glActiveTexture, "glActiveTexture");
    LOAD(p_glViewport, "glViewport");
    LOAD(p_glClearColor, "glClearColor");
    LOAD(p_glClear, "glClear");
    LOAD(p_glEnable, "glEnable");
    LOAD(p_glDisable, "glDisable");
    LOAD(p_glDepthMask, "glDepthMask");
    LOAD(p_glDepthFunc, "glDepthFunc");
    LOAD(p_glBlendFunc, "glBlendFunc");
    LOAD(p_glCullFace, "glCullFace");
    LOAD(p_glFrontFace, "glFrontFace");
    LOAD(p_glDrawArrays, "glDrawArrays");
    LOAD(p_glGenTextures, "glGenTextures");
    LOAD(p_glBindTexture, "glBindTexture");
    LOAD(p_glTexImage2D, "glTexImage2D");
    LOAD(p_glTexParameteri, "glTexParameteri");
    LOAD(p_glPixelStorei, "glPixelStorei");
    LOAD(p_glDeleteTextures, "glDeleteTextures");
    LOAD(p_glReadPixels, "glReadPixels");
    LOAD(p_glGetString, "glGetString");
    return ok;
}

void bf_glViewport(GLint x, GLint y, GLsizei w, GLsizei h) { p_glViewport(x, y, w, h); }
void bf_glClearColor(GLfloat r, GLfloat g, GLfloat b, GLfloat a) { p_glClearColor(r, g, b, a); }
void bf_glClear(GLbitfield mask) { p_glClear(mask); }
void bf_glEnable(GLenum cap) { p_glEnable(cap); }
void bf_glDisable(GLenum cap) { p_glDisable(cap); }
void bf_glDepthMask(GLboolean flag) { p_glDepthMask(flag); }
void bf_glDepthFunc(GLenum func) { p_glDepthFunc(func); }
void bf_glBlendFunc(GLenum s, GLenum d) { p_glBlendFunc(s, d); }
void bf_glCullFace(GLenum mode) { p_glCullFace(mode); }
void bf_glFrontFace(GLenum mode) { p_glFrontFace(mode); }
void bf_glDrawArrays(GLenum mode, GLint first, GLsizei count) { p_glDrawArrays(mode, first, count); }
void bf_glGenTextures(GLsizei n, GLuint *t) { p_glGenTextures(n, t); }
void bf_glBindTexture(GLenum target, GLuint tex) { p_glBindTexture(target, tex); }
void bf_glTexImage2D(GLenum target, GLint level, GLint internal, GLsizei w, GLsizei h,
                     GLint border, GLenum format, GLenum type, const void *pixels) {
    p_glTexImage2D(target, level, internal, w, h, border, format, type, pixels);
}
void bf_glTexParameteri(GLenum target, GLenum pname, GLint param) { p_glTexParameteri(target, pname, param); }
void bf_glPixelStorei(GLenum pname, GLint param) { p_glPixelStorei(pname, param); }
void bf_glDeleteTextures(GLsizei n, const GLuint *t) { p_glDeleteTextures(n, t); }
void bf_glReadPixels(GLint x, GLint y, GLsizei w, GLsizei h, GLenum format, GLenum type, void *pixels) {
    p_glReadPixels(x, y, w, h, format, type, pixels);
}
const GLubyte *bf_glGetString(GLenum name) { return p_glGetString(name); }
