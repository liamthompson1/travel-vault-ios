//
//  ManagedObjectContextFactory.swift
//
//
//  Created by Volodymyr Denysov on 9.09.24.
//

import CoreData
import HXFoundation

enum ManagedObjectContextFactory {

    nonisolated static func eventsContext(
        withAppGroup appGroup: String,
        logger: ConsoleLogger
    ) -> NSManagedObjectContext? {
        guard let modelURL = Bundle.module.url(forResource: "OrionAnalyticsEvent", withExtension: "momd") else {
            logger.error("Failed to locate the OrionAnalyticsEvent.momd in the file system")
            return nil
        }

        guard let model = NSManagedObjectModel(contentsOf: modelURL),
              let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
            logger.error("Couldn't initialize a managed object model with the momd file")
            return nil
        }

        let storeURL = containerURL.appending(path: "OrionAnalyticsEvent.sqlite")

        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)

        do {
            _ = try coordinator.addPersistentStore(
                type: .sqlite,
                at: storeURL,
                options: [
                    NSMigratePersistentStoresAutomaticallyOption: true,
                    NSInferMappingModelAutomaticallyOption: true
                ]
            )
        } catch {
            logger.error(
                "Error adding the events persistent store to a persistent coordinator: \(error.localizedDescription)"
            )
            return nil
        }

        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        return context
    }
}
