/* NVIDIA PhysX — balle de Pong 3D : gravité, rebond amorti, spin, Magnus. */
#include "pg_physx.h"

#include "PxPhysicsAPI.h"

#include <cstdio>

using namespace physx;

static PxDefaultAllocator gAlloc;
static PxDefaultErrorCallback gErr;
static PxFoundation *gFoundation;
static PxPhysics *gPhysics;
static PxScene *gScene;
static PxMaterial *gMaterial;
static PxRigidDynamic *gBall;
static PxRigidStatic *gFloor, *gCeil, *gLeft, *gRight;
static float gCourtW, gCourtH, gRadius;
static int gReady;
static int gLogged;

static PxRigidStatic *make_box(const PxVec3 &half, const PxVec3 &pos) {
    PxRigidStatic *body = gPhysics->createRigidStatic(PxTransform(pos));
    PxShape *shape = gPhysics->createShape(PxBoxGeometry(half), *gMaterial);
    body->attachShape(*shape);
    shape->release();
    gScene->addActor(*body);
    return body;
}

static void place_court(float court_w, float court_h, float radius) {
    const float thick = 0.25f;
    const float half_z = 40.0f;
    if (gFloor && court_w == gCourtW && court_h == gCourtH && radius == gRadius) return;
    if (gFloor) { gScene->removeActor(*gFloor); gFloor->release(); }
    if (gCeil) { gScene->removeActor(*gCeil); gCeil->release(); }
    if (gLeft) { gScene->removeActor(*gLeft); gLeft->release(); }
    if (gRight) { gScene->removeActor(*gRight); gRight->release(); }
    gFloor = make_box(PxVec3(court_w, thick, half_z), PxVec3(0, -thick, 0));
    gCeil = make_box(PxVec3(court_w, thick, half_z), PxVec3(0, court_h + thick, 0));
    gLeft = make_box(PxVec3(thick, court_h, half_z), PxVec3(-court_w * 0.5f - thick, court_h * 0.5f, 0));
    gRight = make_box(PxVec3(thick, court_h, half_z), PxVec3(court_w * 0.5f + thick, court_h * 0.5f, 0));
    if (gBall) {
        gScene->removeActor(*gBall);
        gBall->release();
        gBall = nullptr;
    }
    gBall = PxCreateDynamic(*gPhysics, PxTransform(PxVec3(0, radius + 0.2f, 0)),
                            PxSphereGeometry(radius), *gMaterial, 0.0027f);
    gBall->setAngularDamping(0.35f);
    gBall->setLinearDamping(0.02f);
    gBall->setMaxAngularVelocity(40.0f);
    gScene->addActor(*gBall);
    gCourtW = court_w;
    gCourtH = court_h;
    gRadius = radius;
}

int pg_physx_ready(void) {
    if (gReady) return 1;
    gFoundation = PxCreateFoundation(PX_PHYSICS_VERSION, gAlloc, gErr);
    if (!gFoundation) return 0;
    gPhysics = PxCreatePhysics(PX_PHYSICS_VERSION, *gFoundation, PxTolerancesScale(), true, nullptr);
    if (!gPhysics) return 0;
    PxSceneDesc desc(gPhysics->getTolerancesScale());
    desc.gravity = PxVec3(0.0f, -9.81f, 0.0f);
    desc.cpuDispatcher = PxDefaultCpuDispatcherCreate(1);
    desc.filterShader = PxDefaultSimulationFilterShader;
    gScene = gPhysics->createScene(desc);
    if (!gScene) return 0;
    /* Rebond amorti : la balle perd de l'énergie à chaque contact. */
    gMaterial = gPhysics->createMaterial(0.18f, 0.12f, 0.78f);
    gReady = 1;
    if (!gLogged) {
        std::printf("PhysX actif : gravité, rebond amorti, spin et effet Magnus\n");
        std::fflush(stdout);
        gLogged = 1;
    }
    return 1;
}

int pg_physx_step(float pos[3], float vel[3], float spin[2], float radius,
                  float court_w, float court_h, float dt) {
    PxVec3 before, after, omega, magnus;
    int wall = 0;
    if (!pg_physx_ready() || dt <= 0.0f) return 0;
    place_court(court_w, court_h, radius);
    gBall->setGlobalPose(PxTransform(PxVec3(pos[0], pos[1], pos[2])));
    gBall->setLinearVelocity(PxVec3(vel[0], vel[1], vel[2]));
    /* spin[0] : effet latéral, spin[1] : lift / coupe. */
    omega = PxVec3(spin[1], 0.0f, -spin[0]);
    gBall->setAngularVelocity(omega);
    before = gBall->getLinearVelocity();
    /* Magnus : la rotation dévie la balle perpendiculairement à sa vitesse. */
    magnus = omega.cross(before) * 0.045f;
    gBall->addForce(magnus, PxForceMode::eACCELERATION);
    gScene->simulate(dt);
    gScene->fetchResults(true);
    after = gBall->getGlobalPose().p;
    {
        PxVec3 v = gBall->getLinearVelocity();
        PxVec3 w = gBall->getAngularVelocity();
        pos[0] = after.x;
        pos[1] = after.y;
        pos[2] = after.z;
        vel[0] = v.x;
        vel[1] = v.y;
        vel[2] = v.z;
        spin[0] = -w.z;
        spin[1] = w.x;
    }
    if (pos[1] <= radius + 0.02f || pos[1] >= court_h - radius - 0.02f) wall = 1;
    if (pos[0] <= -court_w * 0.5f + radius + 0.02f || pos[0] >= court_w * 0.5f - radius - 0.02f) wall = 1;
    if ((before.x < 0.0f && vel[0] > 0.0f) || (before.x > 0.0f && vel[0] < 0.0f)) wall = 1;
    if ((before.y < 0.0f && vel[1] > 0.0f) || (before.y > 0.0f && vel[1] < 0.0f)) wall = 1;
    return wall;
}
