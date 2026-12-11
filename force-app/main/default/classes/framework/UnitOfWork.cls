/**
 * @description Minimal Unit of Work. Collects inserts, updates and platform
 * events during a business operation and commits them in one place:
 * - one DML statement per SObjectType (bulk-safe by construction),
 * - parents inserted before children with lookups resolved automatically,
 * - a savepoint so the operation is all-or-nothing,
 * - CRUD/FLS/sharing enforced through `AccessLevel` (USER_MODE by default).
 *
 * Deliberately smaller than fflib's: no deletes, no generic "work" callbacks.
 * It covers what this product needs and stays readable.
 * @group Framework
 */
public inherited sharing class UnitOfWork {
  private final List<Schema.SObjectType> orderedTypes;
  private final AccessLevel accessLevel;
  private final Map<Schema.SObjectType, List<SObject>> newByType = new Map<Schema.SObjectType, List<SObject>>();
  private final Map<Schema.SObjectType, Map<Id, SObject>> dirtyByType = new Map<Schema.SObjectType, Map<Id, SObject>>();
  private final List<Relationship> relationships = new List<Relationship>();
  private final List<SObject> events = new List<SObject>();

  /**
   * @description Unit of work that enforces the running user's permissions.
   * @param orderedTypes Types in commit order (parents first).
   */
  public UnitOfWork(List<Schema.SObjectType> orderedTypes) {
    this(orderedTypes, AccessLevel.USER_MODE);
  }

  /**
   * @description Unit of work with an explicit access level. Use SYSTEM_MODE
   * only for system processes (async jobs, event subscribers) and say why.
   * @param orderedTypes Types in commit order (parents first).
   * @param accessLevel  USER_MODE or SYSTEM_MODE.
   */
  public UnitOfWork(
    List<Schema.SObjectType> orderedTypes,
    AccessLevel accessLevel
  ) {
    this.orderedTypes = orderedTypes;
    this.accessLevel = accessLevel;
    for (Schema.SObjectType sObjectType : orderedTypes) {
      newByType.put(sObjectType, new List<SObject>());
      dirtyByType.put(sObjectType, new Map<Id, SObject>());
    }
  }

  /**
   * @description Registers a record to insert.
   * @param record New record (no Id).
   */
  public void registerNew(SObject record) {
    if (record.Id != null) {
      throw new UnitOfWorkException('registerNew expects a record without Id.');
    }
    typeBucket(newByType, record).add(record);
  }

  /**
   * @description Registers a child whose lookup must point to a parent that
   * is also being inserted in this unit of work.
   * @param record       New child record.
   * @param relatedField Lookup / master-detail field on the child.
   * @param parent       Parent record (may not have an Id yet).
   */
  public void registerNew(
    SObject record,
    Schema.SObjectField relatedField,
    SObject parent
  ) {
    registerNew(record);
    relationships.add(new Relationship(record, relatedField, parent));
  }

  /**
   * @description Registers a record to update. Registering the same Id twice
   * merges the populated fields, so services can update in several steps.
   * @param record Existing record (with Id).
   */
  public void registerDirty(SObject record) {
    if (record.Id == null) {
      throw new UnitOfWorkException('registerDirty expects a record with Id.');
    }
    Map<Id, SObject> bucket = dirtyByType.get(record.getSObjectType());
    if (bucket == null) {
      throw new UnitOfWorkException(
        'Type not registered: ' + record.getSObjectType()
      );
    }
    SObject existing = bucket.get(record.Id);
    if (existing == null) {
      bucket.put(record.Id, record);
    } else {
      for (String fieldName : record.getPopulatedFieldsAsMap().keySet()) {
        existing.put(fieldName, record.get(fieldName));
      }
    }
  }

  /**
   * @description Registers a platform event to publish on commit.
   * @param event Platform event instance.
   */
  public void registerPublish(SObject event) {
    events.add(event);
  }

  /**
   * @description Executes all DML in order inside a savepoint.
   */
  @SuppressWarnings(
    'PMD.OperationWithLimitsInLoop'
  ) // one DML per SObjectType, by design
  public void commitWork() {
    Savepoint savepoint = Database.setSavepoint();
    try {
      for (Schema.SObjectType sObjectType : orderedTypes) {
        List<SObject> records = newByType.get(sObjectType);
        if (!records.isEmpty()) {
          resolveRelationships(sObjectType);
          Database.insert(records, true, accessLevel);
        }
      }
      for (Schema.SObjectType sObjectType : orderedTypes) {
        Map<Id, SObject> records = dirtyByType.get(sObjectType);
        if (!records.isEmpty()) {
          Database.update(records.values(), true, accessLevel);
        }
      }
      if (!events.isEmpty()) {
        EventBus.publish(events);
      }
    } catch (Exception e) {
      Database.rollback(savepoint);
      throw e;
    }
  }

  private void resolveRelationships(Schema.SObjectType sObjectType) {
    for (Relationship relationship : relationships) {
      if (relationship.record.getSObjectType() == sObjectType) {
        relationship.record.put(
          relationship.relatedField,
          relationship.parent.Id
        );
      }
    }
  }

  private List<SObject> typeBucket(
    Map<Schema.SObjectType, List<SObject>> buckets,
    SObject record
  ) {
    List<SObject> bucket = buckets.get(record.getSObjectType());
    if (bucket == null) {
      throw new UnitOfWorkException(
        'Type not registered: ' + record.getSObjectType()
      );
    }
    return bucket;
  }

  private class Relationship {
    final SObject record;
    final Schema.SObjectField relatedField;
    final SObject parent;

    Relationship(
      SObject record,
      Schema.SObjectField relatedField,
      SObject parent
    ) {
      this.record = record;
      this.relatedField = relatedField;
      this.parent = parent;
    }
  }

  /**
   * @description Raised on misuse of the unit of work.
   */
  public class UnitOfWorkException extends Exception {
  }
}
