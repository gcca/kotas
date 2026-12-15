#include <raylib.h>
#include <raymath.h>

int main() {
    SetConfigFlags(FLAG_WINDOW_TRANSPARENT | FLAG_WINDOW_RESIZABLE);
    InitWindow(800, 600, "Sprite - WASD or arrow keys");
    MaximizeWindow();
    SetTargetFPS(60);

    Texture2D sheet = LoadTexture("sprite.png");
    if (!IsTextureValid(sheet)) {
        CloseWindow();
        return 1;
    }

    constexpr int frames = 4;
    const float w = sheet.width / frames;
    const float h = sheet.height;
    SetWindowMinSize(sheet.width / frames, sheet.height);
    Vector2 pos = {(GetScreenWidth() - w) / 2, (GetScreenHeight() - h) / 2};
    float elapsed = 0;

    while (!WindowShouldClose()) {
        Vector2 direction = {};
        if (IsKeyDown(KEY_LEFT)  || IsKeyDown(KEY_A)) direction.x--;
        if (IsKeyDown(KEY_RIGHT) || IsKeyDown(KEY_D)) direction.x++;
        if (IsKeyDown(KEY_UP)    || IsKeyDown(KEY_W)) direction.y--;
        if (IsKeyDown(KEY_DOWN)  || IsKeyDown(KEY_S)) direction.y++;

        const float dt = GetFrameTime();
        pos = Vector2Add(pos, Vector2Scale(Vector2Normalize(direction), 240 * dt));
        pos = Vector2Clamp(pos, {0, 0}, {GetScreenWidth() - w, GetScreenHeight() - h});
        elapsed = (direction.x || direction.y) ? elapsed + dt : 0;
        const int frame = int(elapsed * 8) % frames;

        BeginDrawing();
        ClearBackground(BLANK);
        DrawTextureRec(sheet, {frame * w, 0, w, h}, pos, WHITE);
        EndDrawing();
    }

    UnloadTexture(sheet);
    CloseWindow();
}
