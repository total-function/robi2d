package tests

import "core:testing"

import under_test ".."

@(test)
test_bullet_pool_spawn_to_direction :: proc(t: ^testing.T) {
    //Given
    bullet_pool: under_test.Bullet_Pool
    under_test.bullet_pool_init(&bullet_pool)
    defer under_test.bullet_pool_destroy(&bullet_pool)

    //When
    under_test.bullet_pool_spawn_to_direction(&bullet_pool, {2,2}, {4,4,4}, 8, 16, under_test.Color{32,32,32,32})
    under_test.bullet_pool_spawn_to_direction(&bullet_pool, {2,2}, {4,4,4}, 8, 16, under_test.Color{32,32,32,32})
    result_cap := under_test.bullet_pool_cap(bullet_pool)
    result_len := under_test.bullet_pool_len(bullet_pool)

    //Then
    testing.expect_value(t, result_cap, 31)
    testing.expect_value(t, result_len, 2)
}

@(test)
test_bullet_pool_spawn_to_target :: proc(t: ^testing.T) {
    //Given
    bullet_pool: under_test.Bullet_Pool
    under_test.bullet_pool_init(&bullet_pool)
    defer under_test.bullet_pool_destroy(&bullet_pool)

    //When
    under_test.bullet_pool_spawn_to_target(&bullet_pool,{2,2}, {4,4,4}, 8, {16,16}, under_test.Color{32,32,32,32})
    under_test.bullet_pool_spawn_to_target(&bullet_pool,{2,2}, {4,4,4}, 8, {16,16}, under_test.Color{32,32,32,32})
    result_cap := under_test.bullet_pool_cap(bullet_pool)
    result_len := under_test.bullet_pool_len(bullet_pool)

    //Then
    testing.expect_value(t, result_cap, 31)
    testing.expect_value(t, result_len, 2)
}