//
//  OrionAnalyticsEventCacheDataSource.swift
//
//
//  Created by Volodymyr Denysov on 9.09.24.
//

@preconcurrency import CoreData
import HXFoundation

protocol OrionAnalyticsEventCacheDataSource: Sendable {
    func add(_ analyticsEvent: OrionAnalyticsEvent) async throws(OrionCacheError)
    func delete(withId id: UUID) async throws(OrionCacheError)
    func fetch() async throws(OrionCacheError) -> [OrionAnalyticsEvent]
}

final class OrionAnalyticsEventCacheDataSourceImpl: OrionAnalyticsEventCacheDataSource {

    private let context: NSManagedObjectContext
    private let mapper: OrionAnalyticsEventCacheMapper

    init(managedObjectContext: NSManagedObjectContext, mapper: OrionAnalyticsEventCacheMapper) {
        context = managedObjectContext
        self.mapper = mapper
    }

    func add(_ analyticsEvent: OrionAnalyticsEvent) async throws(OrionCacheError) {
        do {
            try await context.perform { [weak self] in
                guard let self else {
                    return
                }
                let entity = OrionAnalyticsEventEntity(context: self.context)
                try self.mapper.populateEntity(entity, withEvent: analyticsEvent)
                try self.context.save()
            }
        } catch {
            throw .adding(raw: error)
        }
    }

    func delete(withId id: UUID) async throws(OrionCacheError) {
        do {
            try await context.perform { [weak self] in
                guard let self else {
                    return
                }

                let request = OrionAnalyticsEventEntity.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", id as CVarArg)

                let entity: OrionAnalyticsEventEntity

                if let fetchedEntity = try self.context.fetch(request).first {
                    entity = fetchedEntity
                } else {
                    return
                }

                self.context.delete(entity)
                try self.context.save()
            }
        } catch {
            throw .deleting(raw: error)
        }
    }

    func fetch() async throws(OrionCacheError) -> [OrionAnalyticsEvent] {
        do {
            return try await context.perform { [weak self] in
                guard let self else {
                    return []
                }

                let request = OrionAnalyticsEventEntity.fetchRequest()

                return try self.context
                    .fetch(request)
                    .compactMap {
                        try self.mapper.entityToDomain($0)
                    }
            }
        } catch {
            throw OrionCacheError.fetching(raw: error)
        }
    }
}
