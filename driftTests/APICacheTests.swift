import Testing
import Foundation

@testable import drift

struct APICacheTests {

    @Test func setAndGet() async {
        let cache = APICache(maxMemory: 10)
        let key = "test-key"
        let data = "hello".data(using: .utf8)!

        await cache.set(key, data: data, ttl: 60)
        let retrieved = await cache.get(key)
        #expect(retrieved == data)
    }

    @Test func expiredEntryReturnsNil() async {
        let cache = APICache(maxMemory: 10)
        let key = "expired-key"
        let data = "expired".data(using: .utf8)!

        await cache.set(key, data: data, ttl: 0)
        let retrieved = await cache.get(key)
        #expect(retrieved == nil)
    }

    @Test func removeEntry() async {
        let cache = APICache(maxMemory: 10)
        let key = "remove-key"
        let data = "remove".data(using: .utf8)!

        await cache.set(key, data: data, ttl: 60)
        await cache.remove(key)
        let retrieved = await cache.get(key)
        #expect(retrieved == nil)
    }

    @Test func evictsWhenOverCapacity() async {
        let cache = APICache(maxMemory: 3)
        let key1 = "key-1"
        let key2 = "key-2"
        let key3 = "key-3"
        let key4 = "key-4"
        let data = "data".data(using: .utf8)!

        await cache.set(key1, data: data, ttl: 60)
        await cache.set(key2, data: data, ttl: 60)
        await cache.set(key3, data: data, ttl: 60)
        await cache.set(key4, data: data, ttl: 60)

        let v1 = await cache.get(key1)
        #expect(v1 == nil)
    }

    @Test func clearEmptiesCache() async {
        let cache = APICache(maxMemory: 10)
        let key = "clear-key"
        let data = "clear".data(using: .utf8)!

        await cache.set(key, data: data, ttl: 60)
        await cache.clear()
        let retrieved = await cache.get(key)
        #expect(retrieved == nil)
    }
}
