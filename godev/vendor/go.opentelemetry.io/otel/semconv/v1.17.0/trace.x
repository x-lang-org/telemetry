// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

// Code generated from semantic convention specification. DO NOT EDIT.

module semconv

import "go.opentelemetry.io/otel/attribute"

// The shared attributes used to report a single exception associated with a
// span or log.
// ExceptionTypeKey is the attribute Key conforming to the "exception.type"
// semantic conventions. It represents the type of the exception (its
// fully-qualified class name, if applicable). The dynamic type of the
// exception should be preferred over the static type in languages that
// support it.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'java.net.ConnectException', 'OSError'
export const EXCEPTION_TYPE_KEY = ("exception.type" as attribute::Key)
// ExceptionMessageKey is the attribute Key conforming to the
// "exception.message" semantic conventions. It represents the exception
// message.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Division by zero', "Can't convert 'int' object to str
// implicitly"
export const EXCEPTION_MESSAGE_KEY = ("exception.message" as attribute::Key)
// ExceptionStacktraceKey is the attribute Key conforming to the
// "exception.stacktrace" semantic conventions. It represents a stacktrace
// as a string in the natural representation for the language runtime. The
// representation is to be determined and documented by each language SIG.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Exception in thread "main" java.lang.RuntimeException: Test
// exception\\n at '
//  'com.example.GenerateTrace.methodB(GenerateTrace.java:13)\\n at '
//  'com.example.GenerateTrace.methodA(GenerateTrace.java:9)\\n at '
//  'com.example.GenerateTrace.main(GenerateTrace.java:5)'
export const EXCEPTION_STACKTRACE_KEY = ("exception.stacktrace" as attribute::Key)

// ExceptionType returns an attribute KeyValue conforming to the
// "exception.type" semantic conventions. It represents the type of the
// exception (its fully-qualified class name, if applicable). The dynamic type
// of the exception should be preferred over the static type in languages that
// support it.
export function exception_type(val: string) -> attribute::KeyValue {
    return EXCEPTION_TYPE_KEY.string(val)
}

// ExceptionMessage returns an attribute KeyValue conforming to the
// "exception.message" semantic conventions. It represents the exception
// message.
export function exception_message(val: string) -> attribute::KeyValue {
    return EXCEPTION_MESSAGE_KEY.string(val)
}

// ExceptionStacktrace returns an attribute KeyValue conforming to the
// "exception.stacktrace" semantic conventions. It represents a stacktrace as a
// string in the natural representation for the language runtime. The
// representation is to be determined and documented by each language SIG.
export function exception_stacktrace(val: string) -> attribute::KeyValue {
    return EXCEPTION_STACKTRACE_KEY.string(val)
}

// Attributes for Events represented using Log Records.
// EventNameKey is the attribute Key conforming to the "event.name"
// semantic conventions. It represents the name identifies the event.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'click', 'exception'
export const EVENT_NAME_KEY = ("event.name" as attribute::Key)
// EventDomainKey is the attribute Key conforming to the "event.domain"
// semantic conventions. It represents the domain identifies the business
// context for the events.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
// Note: Events across different domains may have same `event.name`, yet be
// unrelated events.
export const EVENT_DOMAIN_KEY = ("event.domain" as attribute::Key)

// Events from browser apps
export let event_domain_browser = EVENT_DOMAIN_KEY.string("browser")
// Events from mobile apps
export let event_domain_device = EVENT_DOMAIN_KEY.string("device")
// Events from Kubernetes
export let event_domain_k8_s = EVENT_DOMAIN_KEY.string("k8s")

// EventName returns an attribute KeyValue conforming to the "event.name"
// semantic conventions. It represents the name identifies the event.
export function event_name(val: string) -> attribute::KeyValue {
    return EVENT_NAME_KEY.string(val)
}

// Span attributes used by AWS Lambda (in addition to general `faas`
// attributes).
// AWSLambdaInvokedARNKey is the attribute Key conforming to the
// "aws.lambda.invoked_arn" semantic conventions. It represents the full
// invoked ARN as provided on the `Context` passed to the function
// (`Lambda-Runtime-Invoked-Function-ARN` header on the
// `/runtime/invocation/next` applicable).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'arn:aws:lambda:us-east-1:123456:function:myfunction:myalias'
// Note: This may be different from `faas.id` if an alias is involved.
export const AWS_LAMBDA_INVOKED_ARN_KEY = ("aws.lambda.invoked_arn" as attribute::Key)

// AWSLambdaInvokedARN returns an attribute KeyValue conforming to the
// "aws.lambda.invoked_arn" semantic conventions. It represents the full
// invoked ARN as provided on the `Context` passed to the function
// (`Lambda-Runtime-Invoked-Function-ARN` header on the
// `/runtime/invocation/next` applicable).
export function aws_lambda_invoked_arn(val: string) -> attribute::KeyValue {
    return AWS_LAMBDA_INVOKED_ARN_KEY.string(val)
}

// Attributes for CloudEvents. CloudEvents is a specification on how to define
// event data in a standard way. These attributes can be attached to spans when
// performing operations with CloudEvents, regardless of the protocol being
// used.
// CloudeventsEventIDKey is the attribute Key conforming to the
// "cloudevents.event_id" semantic conventions. It represents the
// [event_id](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#id)
// uniquely identifies the event.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: '123e4567-e89b-12d3-a456-426614174000', '0001'
export const CLOUDEVENTS_EVENT_ID_KEY = ("cloudevents.event_id" as attribute::Key)
// CloudeventsEventSourceKey is the attribute Key conforming to the
// "cloudevents.event_source" semantic conventions. It represents the
// [source](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#source-1)
// identifies the context in which an event happened.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'https://github.com/cloudevents',
// '/cloudevents/spec/pull/123', 'my-service'
export const CLOUDEVENTS_EVENT_SOURCE_KEY = ("cloudevents.event_source" as attribute::Key)
// CloudeventsEventSpecVersionKey is the attribute Key conforming to the
// "cloudevents.event_spec_version" semantic conventions. It represents the
// [version of the CloudEvents
// specification](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#specversion)
// which the event uses.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '1.0'
export const CLOUDEVENTS_EVENT_SPEC_VERSION_KEY = ("cloudevents.event_spec_version" as attribute::Key)
// CloudeventsEventTypeKey is the attribute Key conforming to the
// "cloudevents.event_type" semantic conventions. It represents the
// [event_type](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#type)
// contains a value describing the type of event related to the originating
// occurrence.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'com.github.pull_request.opened',
// 'com.example.object.deleted.v2'
export const CLOUDEVENTS_EVENT_TYPE_KEY = ("cloudevents.event_type" as attribute::Key)
// CloudeventsEventSubjectKey is the attribute Key conforming to the
// "cloudevents.event_subject" semantic conventions. It represents the
// [subject](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#subject)
// of the event in the context of the event producer (identified by
// source).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'mynewfile.jpg'
export const CLOUDEVENTS_EVENT_SUBJECT_KEY = ("cloudevents.event_subject" as attribute::Key)

// CloudeventsEventID returns an attribute KeyValue conforming to the
// "cloudevents.event_id" semantic conventions. It represents the
// [event_id](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#id)
// uniquely identifies the event.
export function cloudevents_event_id(val: string) -> attribute::KeyValue {
    return CLOUDEVENTS_EVENT_ID_KEY.string(val)
}

// CloudeventsEventSource returns an attribute KeyValue conforming to the
// "cloudevents.event_source" semantic conventions. It represents the
// [source](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#source-1)
// identifies the context in which an event happened.
export function cloudevents_event_source(val: string) -> attribute::KeyValue {
    return CLOUDEVENTS_EVENT_SOURCE_KEY.string(val)
}

// CloudeventsEventSpecVersion returns an attribute KeyValue conforming to
// the "cloudevents.event_spec_version" semantic conventions. It represents the
// [version of the CloudEvents
// specification](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#specversion)
// which the event uses.
export function cloudevents_event_spec_version(val: string) -> attribute::KeyValue {
    return CLOUDEVENTS_EVENT_SPEC_VERSION_KEY.string(val)
}

// CloudeventsEventType returns an attribute KeyValue conforming to the
// "cloudevents.event_type" semantic conventions. It represents the
// [event_type](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#type)
// contains a value describing the type of event related to the originating
// occurrence.
export function cloudevents_event_type(val: string) -> attribute::KeyValue {
    return CLOUDEVENTS_EVENT_TYPE_KEY.string(val)
}

// CloudeventsEventSubject returns an attribute KeyValue conforming to the
// "cloudevents.event_subject" semantic conventions. It represents the
// [subject](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#subject)
// of the event in the context of the event producer (identified by source).
export function cloudevents_event_subject(val: string) -> attribute::KeyValue {
    return CLOUDEVENTS_EVENT_SUBJECT_KEY.string(val)
}

// Semantic conventions for the OpenTracing Shim
// OpentracingRefTypeKey is the attribute Key conforming to the
// "opentracing.ref_type" semantic conventions. It represents the
// parent-child Reference type
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Note: The causal relationship between a child Span and a parent Span.
export const OPENTRACING_REF_TYPE_KEY = ("opentracing.ref_type" as attribute::Key)

// The parent Span depends on the child Span in some capacity
export let opentracing_ref_type_child_of = OPENTRACING_REF_TYPE_KEY.string("child_of")
// The parent Span does not depend in any way on the result of the child Span
export let opentracing_ref_type_follows_from = OPENTRACING_REF_TYPE_KEY.string("follows_from")

// The attributes used to perform database client calls.
// DBSystemKey is the attribute Key conforming to the "db.system" semantic
// conventions. It represents an identifier for the database management
// system (DBMS) product being used. See below for a list of well-known
// identifiers.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
export const DB_SYSTEM_KEY = ("db.system" as attribute::Key)
// DBConnectionStringKey is the attribute Key conforming to the
// "db.connection_string" semantic conventions. It represents the
// connection string used to connect to the database. It is recommended to
// remove embedded credentials.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Server=(localdb)\\v11.0;Integrated Security=true;'
export const DB_CONNECTION_STRING_KEY = ("db.connection_string" as attribute::Key)
// DBUserKey is the attribute Key conforming to the "db.user" semantic
// conventions. It represents the username for accessing the database.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'readonly_user', 'reporting_user'
export const DB_USER_KEY = ("db.user" as attribute::Key)
// DBJDBCDriverClassnameKey is the attribute Key conforming to the
// "db.jdbc.driver_classname" semantic conventions. It represents the
// fully-qualified class name of the [Java Database Connectivity
// (JDBC)](https://docs.oracle.com/javase/8/docs/technotes/guides/jdbc/)
// driver used to connect.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'org.postgresql.Driver',
// 'com.microsoft.sqlserver.jdbc.SQLServerDriver'
export const DBJDBC_DRIVER_CLASSNAME_KEY = ("db.jdbc.driver_classname" as attribute::Key)
// DBNameKey is the attribute Key conforming to the "db.name" semantic
// conventions. It represents the this attribute is used to report the name
// of the database being accessed. For commands that switch the database,
// this should be set to the target database (even if the command fails).
//
// Type: string
// RequirementLevel: ConditionallyRequired (If applicable.)
// Stability: stable
// Examples: 'customers', 'main'
// Note: In some SQL databases, the database name to be used is called
// "schema name". In case there are multiple layers that could be
// considered for database name (e.g. Oracle instance name and schema
// name), the database name to be used is the more specific layer (e.g.
// Oracle schema name).
export const DB_NAME_KEY = ("db.name" as attribute::Key)
// DBStatementKey is the attribute Key conforming to the "db.statement"
// semantic conventions. It represents the database statement being
// executed.
//
// Type: string
// RequirementLevel: ConditionallyRequired (If applicable and not
// explicitly disabled via instrumentation configuration.)
// Stability: stable
// Examples: 'SELECT * FROM wuser_table', 'SET mykey "WuValue"'
// Note: The value may be sanitized to exclude sensitive information.
export const DB_STATEMENT_KEY = ("db.statement" as attribute::Key)
// DBOperationKey is the attribute Key conforming to the "db.operation"
// semantic conventions. It represents the name of the operation being
// executed, e.g. the [MongoDB command
// name](https://docs.mongodb.com/manual/reference/command/#database-operations)
// such as `findAndModify`, or the SQL keyword.
//
// Type: string
// RequirementLevel: ConditionallyRequired (If `db.statement` is not
// applicable.)
// Stability: stable
// Examples: 'findAndModify', 'HMSET', 'SELECT'
// Note: When setting this to an SQL keyword, it is not recommended to
// attempt any client-side parsing of `db.statement` just to get this
// property, but it should be set if the operation name is provided by the
// library being instrumented. If the SQL statement has an ambiguous
// operation, or performs more than one operation, this value may be
// omitted.
export const DB_OPERATION_KEY = ("db.operation" as attribute::Key)

// Some other SQL database. Fallback only. See notes
export let db_system_other_sql = DB_SYSTEM_KEY.string("other_sql")
// Microsoft SQL Server
export let db_system_mssql = DB_SYSTEM_KEY.string("mssql")
// MySQL
export let db_system_my_sql = DB_SYSTEM_KEY.string("mysql")
// Oracle Database
export let db_system_oracle = DB_SYSTEM_KEY.string("oracle")
// IBM DB2
export let db_system_db2 = DB_SYSTEM_KEY.string("db2")
// PostgreSQL
export let db_system_postgre_sql = DB_SYSTEM_KEY.string("postgresql")
// Amazon Redshift
export let db_system_redshift = DB_SYSTEM_KEY.string("redshift")
// Apache Hive
export let db_system_hive = DB_SYSTEM_KEY.string("hive")
// Cloudscape
export let db_system_cloudscape = DB_SYSTEM_KEY.string("cloudscape")
// HyperSQL DataBase
export let db_system_hsqldb = DB_SYSTEM_KEY.string("hsqldb")
// Progress Database
export let db_system_progress = DB_SYSTEM_KEY.string("progress")
// SAP MaxDB
export let db_system_max_db = DB_SYSTEM_KEY.string("maxdb")
// SAP HANA
export let db_system_hana_db = DB_SYSTEM_KEY.string("hanadb")
// Ingres
export let db_system_ingres = DB_SYSTEM_KEY.string("ingres")
// FirstSQL
export let db_system_first_sql = DB_SYSTEM_KEY.string("firstsql")
// EnterpriseDB
export let db_system_edb = DB_SYSTEM_KEY.string("edb")
// InterSystems Caché
export let db_system_cache = DB_SYSTEM_KEY.string("cache")
// Adabas (Adaptable Database System)
export let db_system_adabas = DB_SYSTEM_KEY.string("adabas")
// Firebird
export let db_system_firebird = DB_SYSTEM_KEY.string("firebird")
// Apache Derby
export let db_system_derby = DB_SYSTEM_KEY.string("derby")
// FileMaker
export let db_system_filemaker = DB_SYSTEM_KEY.string("filemaker")
// Informix
export let db_system_informix = DB_SYSTEM_KEY.string("informix")
// InstantDB
export let db_system_instant_db = DB_SYSTEM_KEY.string("instantdb")
// InterBase
export let db_system_interbase = DB_SYSTEM_KEY.string("interbase")
// MariaDB
export let db_system_maria_db = DB_SYSTEM_KEY.string("mariadb")
// Netezza
export let db_system_netezza = DB_SYSTEM_KEY.string("netezza")
// Pervasive PSQL
export let db_system_pervasive = DB_SYSTEM_KEY.string("pervasive")
// PointBase
export let db_system_pointbase = DB_SYSTEM_KEY.string("pointbase")
// SQLite
export let db_system_sqlite = DB_SYSTEM_KEY.string("sqlite")
// Sybase
export let db_system_sybase = DB_SYSTEM_KEY.string("sybase")
// Teradata
export let db_system_teradata = DB_SYSTEM_KEY.string("teradata")
// Vertica
export let db_system_vertica = DB_SYSTEM_KEY.string("vertica")
// H2
export let db_system_h2 = DB_SYSTEM_KEY.string("h2")
// ColdFusion IMQ
export let db_system_coldfusion = DB_SYSTEM_KEY.string("coldfusion")
// Apache Cassandra
export let db_system_cassandra = DB_SYSTEM_KEY.string("cassandra")
// Apache HBase
export let db_system_h_base = DB_SYSTEM_KEY.string("hbase")
// MongoDB
export let db_system_mongo_db = DB_SYSTEM_KEY.string("mongodb")
// Redis
export let db_system_redis = DB_SYSTEM_KEY.string("redis")
// Couchbase
export let db_system_couchbase = DB_SYSTEM_KEY.string("couchbase")
// CouchDB
export let db_system_couch_db = DB_SYSTEM_KEY.string("couchdb")
// Microsoft Azure Cosmos DB
export let db_system_cosmos_db = DB_SYSTEM_KEY.string("cosmosdb")
// Amazon DynamoDB
export let db_system_dynamo_db = DB_SYSTEM_KEY.string("dynamodb")
// Neo4j
export let db_system_neo4j = DB_SYSTEM_KEY.string("neo4j")
// Apache Geode
export let db_system_geode = DB_SYSTEM_KEY.string("geode")
// Elasticsearch
export let db_system_elasticsearch = DB_SYSTEM_KEY.string("elasticsearch")
// Memcached
export let db_system_memcached = DB_SYSTEM_KEY.string("memcached")
// CockroachDB
export let db_system_cockroachdb = DB_SYSTEM_KEY.string("cockroachdb")
// OpenSearch
export let db_system_opensearch = DB_SYSTEM_KEY.string("opensearch")
// ClickHouse
export let db_system_clickhouse = DB_SYSTEM_KEY.string("clickhouse")

// DBConnectionString returns an attribute KeyValue conforming to the
// "db.connection_string" semantic conventions. It represents the connection
// string used to connect to the database. It is recommended to remove embedded
// credentials.
export function db_connection_string(val: string) -> attribute::KeyValue {
    return DB_CONNECTION_STRING_KEY.string(val)
}

// DBUser returns an attribute KeyValue conforming to the "db.user" semantic
// conventions. It represents the username for accessing the database.
export function db_user(val: string) -> attribute::KeyValue {
    return DB_USER_KEY.string(val)
}

// DBJDBCDriverClassname returns an attribute KeyValue conforming to the
// "db.jdbc.driver_classname" semantic conventions. It represents the
// fully-qualified class name of the [Java Database Connectivity
// (JDBC)](https://docs.oracle.com/javase/8/docs/technotes/guides/jdbc/) driver
// used to connect.
export function dbjdbc_driver_classname(val: string) -> attribute::KeyValue {
    return DBJDBC_DRIVER_CLASSNAME_KEY.string(val)
}

// DBName returns an attribute KeyValue conforming to the "db.name" semantic
// conventions. It represents the this attribute is used to report the name of
// the database being accessed. For commands that switch the database, this
// should be set to the target database (even if the command fails).
export function db_name(val: string) -> attribute::KeyValue {
    return DB_NAME_KEY.string(val)
}

// DBStatement returns an attribute KeyValue conforming to the
// "db.statement" semantic conventions. It represents the database statement
// being executed.
export function db_statement(val: string) -> attribute::KeyValue {
    return DB_STATEMENT_KEY.string(val)
}

// DBOperation returns an attribute KeyValue conforming to the
// "db.operation" semantic conventions. It represents the name of the operation
// being executed, e.g. the [MongoDB command
// name](https://docs.mongodb.com/manual/reference/command/#database-operations)
// such as `findAndModify`, or the SQL keyword.
export function db_operation(val: string) -> attribute::KeyValue {
    return DB_OPERATION_KEY.string(val)
}

// Connection-level attributes for Microsoft SQL Server
// DBMSSQLInstanceNameKey is the attribute Key conforming to the
// "db.mssql.instance_name" semantic conventions. It represents the
// Microsoft SQL Server [instance
// name](https://docs.microsoft.com/en-us/sql/connect/jdbc/building-the-connection-url?view=sql-server-ver15)
// connecting to. This name is used to determine the port of a named
// instance.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'MSSQLSERVER'
// Note: If setting a `db.mssql.instance_name`, `net.peer.port` is no
// longer required (but still recommended if non-standard).
export const DBMSSQL_INSTANCE_NAME_KEY = ("db.mssql.instance_name" as attribute::Key)

// DBMSSQLInstanceName returns an attribute KeyValue conforming to the
// "db.mssql.instance_name" semantic conventions. It represents the Microsoft
// SQL Server [instance
// name](https://docs.microsoft.com/en-us/sql/connect/jdbc/building-the-connection-url?view=sql-server-ver15)
// connecting to. This name is used to determine the port of a named instance.
export function dbmssql_instance_name(val: string) -> attribute::KeyValue {
    return DBMSSQL_INSTANCE_NAME_KEY.string(val)
}

// Call-level attributes for Cassandra
// DBCassandraPageSizeKey is the attribute Key conforming to the
// "db.cassandra.page_size" semantic conventions. It represents the fetch
// size used for paging, i.e. how many rows will be returned at once.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 5000
export const DB_CASSANDRA_PAGE_SIZE_KEY = ("db.cassandra.page_size" as attribute::Key)
// DBCassandraConsistencyLevelKey is the attribute Key conforming to the
// "db.cassandra.consistency_level" semantic conventions. It represents the
// consistency level of the query. Based on consistency values from
// [CQL](https://docs.datastax.com/en/cassandra-oss/3.0/cassandra/dml/dmlConfigConsistency.html).
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const DB_CASSANDRA_CONSISTENCY_LEVEL_KEY = ("db.cassandra.consistency_level" as attribute::Key)
// DBCassandraTableKey is the attribute Key conforming to the
// "db.cassandra.table" semantic conventions. It represents the name of the
// primary table that the operation is acting upon, including the keyspace
// name (if applicable).
//
// Type: string
// RequirementLevel: Recommended
// Stability: stable
// Examples: 'mytable'
// Note: This mirrors the db.sql.table attribute but references cassandra
// rather than sql. It is not recommended to attempt any client-side
// parsing of `db.statement` just to get this property, but it should be
// set if it is provided by the library being instrumented. If the
// operation is acting upon an anonymous table, or more than one table,
// this value MUST NOT be set.
export const DB_CASSANDRA_TABLE_KEY = ("db.cassandra.table" as attribute::Key)
// DBCassandraIdempotenceKey is the attribute Key conforming to the
// "db.cassandra.idempotence" semantic conventions. It represents the
// whether or not the query is idempotent.
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const DB_CASSANDRA_IDEMPOTENCE_KEY = ("db.cassandra.idempotence" as attribute::Key)
// DBCassandraSpeculativeExecutionCountKey is the attribute Key conforming
// to the "db.cassandra.speculative_execution_count" semantic conventions.
// It represents the number of times a query was speculatively executed.
// Not set or `0` if the query was not executed speculatively.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 0, 2
export const DB_CASSANDRA_SPECULATIVE_EXECUTION_COUNT_KEY = ("db.cassandra.speculative_execution_count" as attribute::Key)
// DBCassandraCoordinatorIDKey is the attribute Key conforming to the
// "db.cassandra.coordinator.id" semantic conventions. It represents the ID
// of the coordinating node for a query.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'be13faa2-8574-4d71-926d-27f16cf8a7af'
export const DB_CASSANDRA_COORDINATOR_ID_KEY = ("db.cassandra.coordinator.id" as attribute::Key)
// DBCassandraCoordinatorDCKey is the attribute Key conforming to the
// "db.cassandra.coordinator.dc" semantic conventions. It represents the
// data center of the coordinating node for a query.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'us-west-2'
export const DB_CASSANDRA_COORDINATOR_DC_KEY = ("db.cassandra.coordinator.dc" as attribute::Key)

// all
export let db_cassandra_consistency_level_all = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("all")
// each_quorum
export let db_cassandra_consistency_level_each_quorum = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("each_quorum")
// quorum
export let db_cassandra_consistency_level_quorum = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("quorum")
// local_quorum
export let db_cassandra_consistency_level_local_quorum = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("local_quorum")
// one
export let db_cassandra_consistency_level_one = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("one")
// two
export let db_cassandra_consistency_level_two = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("two")
// three
export let db_cassandra_consistency_level_three = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("three")
// local_one
export let db_cassandra_consistency_level_local_one = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("local_one")
// any
export let db_cassandra_consistency_level_any = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("any")
// serial
export let db_cassandra_consistency_level_serial = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("serial")
// local_serial
export let db_cassandra_consistency_level_local_serial = DB_CASSANDRA_CONSISTENCY_LEVEL_KEY.string("local_serial")

// DBCassandraPageSize returns an attribute KeyValue conforming to the
// "db.cassandra.page_size" semantic conventions. It represents the fetch size
// used for paging, i.e. how many rows will be returned at once.
export function db_cassandra_page_size(val: integer) -> attribute::KeyValue {
    return DB_CASSANDRA_PAGE_SIZE_KEY.int(val)
}

// DBCassandraTable returns an attribute KeyValue conforming to the
// "db.cassandra.table" semantic conventions. It represents the name of the
// primary table that the operation is acting upon, including the keyspace name
// (if applicable).
export function db_cassandra_table(val: string) -> attribute::KeyValue {
    return DB_CASSANDRA_TABLE_KEY.string(val)
}

// DBCassandraIdempotence returns an attribute KeyValue conforming to the
// "db.cassandra.idempotence" semantic conventions. It represents the whether
// or not the query is idempotent.
export function db_cassandra_idempotence(val: boolean) -> attribute::KeyValue {
    return DB_CASSANDRA_IDEMPOTENCE_KEY.bool(val)
}

// DBCassandraSpeculativeExecutionCount returns an attribute KeyValue
// conforming to the "db.cassandra.speculative_execution_count" semantic
// conventions. It represents the number of times a query was speculatively
// executed. Not set or `0` if the query was not executed speculatively.
export function db_cassandra_speculative_execution_count(val: integer) -> attribute::KeyValue {
    return DB_CASSANDRA_SPECULATIVE_EXECUTION_COUNT_KEY.int(val)
}

// DBCassandraCoordinatorID returns an attribute KeyValue conforming to the
// "db.cassandra.coordinator.id" semantic conventions. It represents the ID of
// the coordinating node for a query.
export function db_cassandra_coordinator_id(val: string) -> attribute::KeyValue {
    return DB_CASSANDRA_COORDINATOR_ID_KEY.string(val)
}

// DBCassandraCoordinatorDC returns an attribute KeyValue conforming to the
// "db.cassandra.coordinator.dc" semantic conventions. It represents the data
// center of the coordinating node for a query.
export function db_cassandra_coordinator_dc(val: string) -> attribute::KeyValue {
    return DB_CASSANDRA_COORDINATOR_DC_KEY.string(val)
}

// Call-level attributes for Redis
// DBRedisDBIndexKey is the attribute Key conforming to the
// "db.redis.database_index" semantic conventions. It represents the index
// of the database being accessed as used in the [`SELECT`
// command](https://redis.io/commands/select), provided as an integer. To
// be used instead of the generic `db.name` attribute.
//
// Type: int
// RequirementLevel: ConditionallyRequired (If other than the default
// database (`0`).)
// Stability: stable
// Examples: 0, 1, 15
export const DB_REDIS_DB_INDEX_KEY = ("db.redis.database_index" as attribute::Key)

// DBRedisDBIndex returns an attribute KeyValue conforming to the
// "db.redis.database_index" semantic conventions. It represents the index of
// the database being accessed as used in the [`SELECT`
// command](https://redis.io/commands/select), provided as an integer. To be
// used instead of the generic `db.name` attribute.
export function db_redis_db_index(val: integer) -> attribute::KeyValue {
    return DB_REDIS_DB_INDEX_KEY.int(val)
}

// Call-level attributes for MongoDB
// DBMongoDBCollectionKey is the attribute Key conforming to the
// "db.mongodb.collection" semantic conventions. It represents the
// collection being accessed within the database stated in `db.name`.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'customers', 'products'
export const DB_MONGO_DB_COLLECTION_KEY = ("db.mongodb.collection" as attribute::Key)

// DBMongoDBCollection returns an attribute KeyValue conforming to the
// "db.mongodb.collection" semantic conventions. It represents the collection
// being accessed within the database stated in `db.name`.
export function db_mongo_db_collection(val: string) -> attribute::KeyValue {
    return DB_MONGO_DB_COLLECTION_KEY.string(val)
}

// Call-level attributes for SQL databases
// DBSQLTableKey is the attribute Key conforming to the "db.sql.table"
// semantic conventions. It represents the name of the primary table that
// the operation is acting upon, including the database name (if
// applicable).
//
// Type: string
// RequirementLevel: Recommended
// Stability: stable
// Examples: 'public.users', 'customers'
// Note: It is not recommended to attempt any client-side parsing of
// `db.statement` just to get this property, but it should be set if it is
// provided by the library being instrumented. If the operation is acting
// upon an anonymous table, or more than one table, this value MUST NOT be
// set.
export const DBSQL_TABLE_KEY = ("db.sql.table" as attribute::Key)

// DBSQLTable returns an attribute KeyValue conforming to the "db.sql.table"
// semantic conventions. It represents the name of the primary table that the
// operation is acting upon, including the database name (if applicable).
export function dbsql_table(val: string) -> attribute::KeyValue {
    return DBSQL_TABLE_KEY.string(val)
}

// Span attributes used by non-OTLP exporters to represent OpenTelemetry Span's
// concepts.
// OtelStatusCodeKey is the attribute Key conforming to the
// "otel.status_code" semantic conventions. It represents the name of the
// code, either "OK" or "ERROR". MUST NOT be set if the status code is
// UNSET.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const OTEL_STATUS_CODE_KEY = ("otel.status_code" as attribute::Key)
// OtelStatusDescriptionKey is the attribute Key conforming to the
// "otel.status_description" semantic conventions. It represents the
// description of the Status if it has a value, otherwise not set.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'resource not found'
export const OTEL_STATUS_DESCRIPTION_KEY = ("otel.status_description" as attribute::Key)

// The operation has been validated by an Application developer or Operator to have completed successfully
export let otel_status_code_ok = OTEL_STATUS_CODE_KEY.string("OK")
// The operation contains an error
export let otel_status_code_error = OTEL_STATUS_CODE_KEY.string("ERROR")

// OtelStatusDescription returns an attribute KeyValue conforming to the
// "otel.status_description" semantic conventions. It represents the
// description of the Status if it has a value, otherwise not set.
export function otel_status_description(val: string) -> attribute::KeyValue {
    return OTEL_STATUS_DESCRIPTION_KEY.string(val)
}

// This semantic convention describes an instance of a function that runs
// without provisioning or managing of servers (also known as serverless
// functions or Function as a Service (FaaS)) with spans.
// FaaSTriggerKey is the attribute Key conforming to the "faas.trigger"
// semantic conventions. It represents the type of the trigger which caused
// this function execution.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Note: For the server/consumer span on the incoming side,
// `faas.trigger` MUST be set.
//
// Clients invoking FaaS instances usually cannot set `faas.trigger`,
// since they would typically need to look in the payload to determine
// the event type. If clients set it, it should be the same as the
// trigger that corresponding incoming would have (i.e., this has
// nothing to do with the underlying transport used to make the API
// call to invoke the lambda, which is often HTTP).
export const FAA_S_TRIGGER_KEY = ("faas.trigger" as attribute::Key)
// FaaSExecutionKey is the attribute Key conforming to the "faas.execution"
// semantic conventions. It represents the execution ID of the current
// function execution.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'af9d5aa4-a685-4c5f-a22b-444f80b3cc28'
export const FAA_S_EXECUTION_KEY = ("faas.execution" as attribute::Key)

// A response to some data source operation such as a database or filesystem read/write
export let faa_s_trigger_datasource = FAA_S_TRIGGER_KEY.string("datasource")
// To provide an answer to an inbound HTTP request
export let faa_s_trigger_http = FAA_S_TRIGGER_KEY.string("http")
// A function is set to be executed when messages are sent to a messaging system
export let faa_s_trigger_pubsub = FAA_S_TRIGGER_KEY.string("pubsub")
// A function is scheduled to be executed regularly
export let faa_s_trigger_timer = FAA_S_TRIGGER_KEY.string("timer")
// If none of the others apply
export let faa_s_trigger_other = FAA_S_TRIGGER_KEY.string("other")

// FaaSExecution returns an attribute KeyValue conforming to the
// "faas.execution" semantic conventions. It represents the execution ID of the
// current function execution.
export function faa_s_execution(val: string) -> attribute::KeyValue {
    return FAA_S_EXECUTION_KEY.string(val)
}

// Semantic Convention for FaaS triggered as a response to some data source
// operation such as a database or filesystem read/write.
// FaaSDocumentCollectionKey is the attribute Key conforming to the
// "faas.document.collection" semantic conventions. It represents the name
// of the source on which the triggering operation was performed. For
// example, in Cloud Storage or S3 corresponds to the bucket name, and in
// Cosmos DB to the database name.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'myBucketName', 'myDBName'
export const FAA_S_DOCUMENT_COLLECTION_KEY = ("faas.document.collection" as attribute::Key)
// FaaSDocumentOperationKey is the attribute Key conforming to the
// "faas.document.operation" semantic conventions. It represents the
// describes the type of the operation that was performed on the data.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
export const FAA_S_DOCUMENT_OPERATION_KEY = ("faas.document.operation" as attribute::Key)
// FaaSDocumentTimeKey is the attribute Key conforming to the
// "faas.document.time" semantic conventions. It represents a string
// containing the time when the data was accessed in the [ISO
// 8601](https://www.iso.org/iso-8601-date-and-time-format.html) format
// expressed in [UTC](https://www.w3.org/TR/NOTE-datetime).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '2020-01-23T13:47:06Z'
export const FAA_S_DOCUMENT_TIME_KEY = ("faas.document.time" as attribute::Key)
// FaaSDocumentNameKey is the attribute Key conforming to the
// "faas.document.name" semantic conventions. It represents the document
// name/table subjected to the operation. For example, in Cloud Storage or
// S3 is the name of the file, and in Cosmos DB the table name.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'myFile.txt', 'myTableName'
export const FAA_S_DOCUMENT_NAME_KEY = ("faas.document.name" as attribute::Key)

// When a new object is created
export let faa_s_document_operation_insert = FAA_S_DOCUMENT_OPERATION_KEY.string("insert")
// When an object is modified
export let faa_s_document_operation_edit = FAA_S_DOCUMENT_OPERATION_KEY.string("edit")
// When an object is deleted
export let faa_s_document_operation_delete = FAA_S_DOCUMENT_OPERATION_KEY.string("delete")

// FaaSDocumentCollection returns an attribute KeyValue conforming to the
// "faas.document.collection" semantic conventions. It represents the name of
// the source on which the triggering operation was performed. For example, in
// Cloud Storage or S3 corresponds to the bucket name, and in Cosmos DB to the
// database name.
export function faa_s_document_collection(val: string) -> attribute::KeyValue {
    return FAA_S_DOCUMENT_COLLECTION_KEY.string(val)
}

// FaaSDocumentTime returns an attribute KeyValue conforming to the
// "faas.document.time" semantic conventions. It represents a string containing
// the time when the data was accessed in the [ISO
// 8601](https://www.iso.org/iso-8601-date-and-time-format.html) format
// expressed in [UTC](https://www.w3.org/TR/NOTE-datetime).
export function faa_s_document_time(val: string) -> attribute::KeyValue {
    return FAA_S_DOCUMENT_TIME_KEY.string(val)
}

// FaaSDocumentName returns an attribute KeyValue conforming to the
// "faas.document.name" semantic conventions. It represents the document
// name/table subjected to the operation. For example, in Cloud Storage or S3
// is the name of the file, and in Cosmos DB the table name.
export function faa_s_document_name(val: string) -> attribute::KeyValue {
    return FAA_S_DOCUMENT_NAME_KEY.string(val)
}

// Semantic Convention for FaaS scheduled to be executed regularly.
// FaaSTimeKey is the attribute Key conforming to the "faas.time" semantic
// conventions. It represents a string containing the function invocation
// time in the [ISO
// 8601](https://www.iso.org/iso-8601-date-and-time-format.html) format
// expressed in [UTC](https://www.w3.org/TR/NOTE-datetime).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '2020-01-23T13:47:06Z'
export const FAA_S_TIME_KEY = ("faas.time" as attribute::Key)
// FaaSCronKey is the attribute Key conforming to the "faas.cron" semantic
// conventions. It represents a string containing the schedule period as
// [Cron
// Expression](https://docs.oracle.com/cd/E12058_01/doc/doc.1014/e12030/cron_expressions.htm).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '0/5 * * * ? *'
export const FAA_S_CRON_KEY = ("faas.cron" as attribute::Key)

// FaaSTime returns an attribute KeyValue conforming to the "faas.time"
// semantic conventions. It represents a string containing the function
// invocation time in the [ISO
// 8601](https://www.iso.org/iso-8601-date-and-time-format.html) format
// expressed in [UTC](https://www.w3.org/TR/NOTE-datetime).
export function faa_s_time(val: string) -> attribute::KeyValue {
    return FAA_S_TIME_KEY.string(val)
}

// FaaSCron returns an attribute KeyValue conforming to the "faas.cron"
// semantic conventions. It represents a string containing the schedule period
// as [Cron
// Expression](https://docs.oracle.com/cd/E12058_01/doc/doc.1014/e12030/cron_expressions.htm).
export function faa_s_cron(val: string) -> attribute::KeyValue {
    return FAA_S_CRON_KEY.string(val)
}

// Contains additional attributes for incoming FaaS spans.
// FaaSColdstartKey is the attribute Key conforming to the "faas.coldstart"
// semantic conventions. It represents a boolean that is true if the
// serverless function is executed for the first time (aka cold-start).
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const FAA_S_COLDSTART_KEY = ("faas.coldstart" as attribute::Key)

// FaaSColdstart returns an attribute KeyValue conforming to the
// "faas.coldstart" semantic conventions. It represents a boolean that is true
// if the serverless function is executed for the first time (aka cold-start).
export function faa_s_coldstart(val: boolean) -> attribute::KeyValue {
    return FAA_S_COLDSTART_KEY.bool(val)
}

// Contains additional attributes for outgoing FaaS spans.
// FaaSInvokedNameKey is the attribute Key conforming to the
// "faas.invoked_name" semantic conventions. It represents the name of the
// invoked function.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'my-function'
// Note: SHOULD be equal to the `faas.name` resource attribute of the
// invoked function.
export const FAA_S_INVOKED_NAME_KEY = ("faas.invoked_name" as attribute::Key)
// FaaSInvokedProviderKey is the attribute Key conforming to the
// "faas.invoked_provider" semantic conventions. It represents the cloud
// provider of the invoked function.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
// Note: SHOULD be equal to the `cloud.provider` resource attribute of the
// invoked function.
export const FAA_S_INVOKED_PROVIDER_KEY = ("faas.invoked_provider" as attribute::Key)
// FaaSInvokedRegionKey is the attribute Key conforming to the
// "faas.invoked_region" semantic conventions. It represents the cloud
// region of the invoked function.
//
// Type: string
// RequirementLevel: ConditionallyRequired (For some cloud providers, like
// AWS or GCP, the region in which a function is hosted is essential to
// uniquely identify the function and also part of its endpoint. Since it's
// part of the endpoint being called, the region is always known to
// clients. In these cases, `faas.invoked_region` MUST be set accordingly.
// If the region is unknown to the client or not required for identifying
// the invoked function, setting `faas.invoked_region` is optional.)
// Stability: stable
// Examples: 'eu-central-1'
// Note: SHOULD be equal to the `cloud.region` resource attribute of the
// invoked function.
export const FAA_S_INVOKED_REGION_KEY = ("faas.invoked_region" as attribute::Key)

// Alibaba Cloud
export let faa_s_invoked_provider_alibaba_cloud = FAA_S_INVOKED_PROVIDER_KEY.string("alibaba_cloud")
// Amazon Web Services
export let faa_s_invoked_provider_aws = FAA_S_INVOKED_PROVIDER_KEY.string("aws")
// Microsoft Azure
export let faa_s_invoked_provider_azure = FAA_S_INVOKED_PROVIDER_KEY.string("azure")
// Google Cloud Platform
export let faa_s_invoked_provider_gcp = FAA_S_INVOKED_PROVIDER_KEY.string("gcp")
// Tencent Cloud
export let faa_s_invoked_provider_tencent_cloud = FAA_S_INVOKED_PROVIDER_KEY.string("tencent_cloud")

// FaaSInvokedName returns an attribute KeyValue conforming to the
// "faas.invoked_name" semantic conventions. It represents the name of the
// invoked function.
export function faa_s_invoked_name(val: string) -> attribute::KeyValue {
    return FAA_S_INVOKED_NAME_KEY.string(val)
}

// FaaSInvokedRegion returns an attribute KeyValue conforming to the
// "faas.invoked_region" semantic conventions. It represents the cloud region
// of the invoked function.
export function faa_s_invoked_region(val: string) -> attribute::KeyValue {
    return FAA_S_INVOKED_REGION_KEY.string(val)
}

// These attributes may be used for any network related operation.
// NetTransportKey is the attribute Key conforming to the "net.transport"
// semantic conventions. It represents the transport protocol used. See
// note below.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const NET_TRANSPORT_KEY = ("net.transport" as attribute::Key)
// NetAppProtocolNameKey is the attribute Key conforming to the
// "net.app.protocol.name" semantic conventions. It represents the
// application layer protocol used. The value SHOULD be normalized to
// lowercase.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'amqp', 'http', 'mqtt'
export const NET_APP_PROTOCOL_NAME_KEY = ("net.app.protocol.name" as attribute::Key)
// NetAppProtocolVersionKey is the attribute Key conforming to the
// "net.app.protocol.version" semantic conventions. It represents the
// version of the application layer protocol used. See note below.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '3.1.1'
// Note: `net.app.protocol.version` refers to the version of the protocol
// used and might be different from the protocol client's version. If the
// HTTP client used has a version of `0.27.2`, but sends HTTP version
// `1.1`, this attribute should be set to `1.1`.
export const NET_APP_PROTOCOL_VERSION_KEY = ("net.app.protocol.version" as attribute::Key)
// NetSockPeerNameKey is the attribute Key conforming to the
// "net.sock.peer.name" semantic conventions. It represents the remote
// socket peer name.
//
// Type: string
// RequirementLevel: Recommended (If available and different from
// `net.peer.name` and if `net.sock.peer.addr` is set.)
// Stability: stable
// Examples: 'proxy.example.com'
export const NET_SOCK_PEER_NAME_KEY = ("net.sock.peer.name" as attribute::Key)
// NetSockPeerAddrKey is the attribute Key conforming to the
// "net.sock.peer.addr" semantic conventions. It represents the remote
// socket peer address: IPv4 or IPv6 for internet protocols, path for local
// communication,
// [etc](https://man7.org/linux/man-pages/man7/address_families.7.html).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '127.0.0.1', '/tmp/mysql.sock'
export const NET_SOCK_PEER_ADDR_KEY = ("net.sock.peer.addr" as attribute::Key)
// NetSockPeerPortKey is the attribute Key conforming to the
// "net.sock.peer.port" semantic conventions. It represents the remote
// socket peer port.
//
// Type: int
// RequirementLevel: Recommended (If defined for the address family and if
// different than `net.peer.port` and if `net.sock.peer.addr` is set.)
// Stability: stable
// Examples: 16456
export const NET_SOCK_PEER_PORT_KEY = ("net.sock.peer.port" as attribute::Key)
// NetSockFamilyKey is the attribute Key conforming to the
// "net.sock.family" semantic conventions. It represents the protocol
// [address
// family](https://man7.org/linux/man-pages/man7/address_families.7.html)
// which is used for communication.
//
// Type: Enum
// RequirementLevel: ConditionallyRequired (If different than `inet` and if
// any of `net.sock.peer.addr` or `net.sock.host.addr` are set. Consumers
// of telemetry SHOULD accept both IPv4 and IPv6 formats for the address in
// `net.sock.peer.addr` if `net.sock.family` is not set. This is to support
// instrumentations that follow previous versions of this document.)
// Stability: stable
// Examples: 'inet6', 'bluetooth'
export const NET_SOCK_FAMILY_KEY = ("net.sock.family" as attribute::Key)
// NetPeerNameKey is the attribute Key conforming to the "net.peer.name"
// semantic conventions. It represents the logical remote hostname, see
// note below.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'example.com'
// Note: `net.peer.name` SHOULD NOT be set if capturing it would require an
// extra DNS lookup.
export const NET_PEER_NAME_KEY = ("net.peer.name" as attribute::Key)
// NetPeerPortKey is the attribute Key conforming to the "net.peer.port"
// semantic conventions. It represents the logical remote port number
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 80, 8080, 443
export const NET_PEER_PORT_KEY = ("net.peer.port" as attribute::Key)
// NetHostNameKey is the attribute Key conforming to the "net.host.name"
// semantic conventions. It represents the logical local hostname or
// similar, see note below.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'localhost'
export const NET_HOST_NAME_KEY = ("net.host.name" as attribute::Key)
// NetHostPortKey is the attribute Key conforming to the "net.host.port"
// semantic conventions. It represents the logical local port number,
// preferably the one that the peer used to connect
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 8080
export const NET_HOST_PORT_KEY = ("net.host.port" as attribute::Key)
// NetSockHostAddrKey is the attribute Key conforming to the
// "net.sock.host.addr" semantic conventions. It represents the local
// socket address. Useful in case of a multi-IP host.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '192.168.0.1'
export const NET_SOCK_HOST_ADDR_KEY = ("net.sock.host.addr" as attribute::Key)
// NetSockHostPortKey is the attribute Key conforming to the
// "net.sock.host.port" semantic conventions. It represents the local
// socket port number.
//
// Type: int
// RequirementLevel: Recommended (If defined for the address family and if
// different than `net.host.port` and if `net.sock.host.addr` is set.)
// Stability: stable
// Examples: 35555
export const NET_SOCK_HOST_PORT_KEY = ("net.sock.host.port" as attribute::Key)
// NetHostConnectionTypeKey is the attribute Key conforming to the
// "net.host.connection.type" semantic conventions. It represents the
// internet connection type currently being used by the host.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Examples: 'wifi'
export const NET_HOST_CONNECTION_TYPE_KEY = ("net.host.connection.type" as attribute::Key)
// NetHostConnectionSubtypeKey is the attribute Key conforming to the
// "net.host.connection.subtype" semantic conventions. It represents the
// this describes more details regarding the connection.type. It may be the
// type of cell technology connection, but it could be used for describing
// details about a wifi connection.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Examples: 'LTE'
export const NET_HOST_CONNECTION_SUBTYPE_KEY = ("net.host.connection.subtype" as attribute::Key)
// NetHostCarrierNameKey is the attribute Key conforming to the
// "net.host.carrier.name" semantic conventions. It represents the name of
// the mobile carrier.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'sprint'
export const NET_HOST_CARRIER_NAME_KEY = ("net.host.carrier.name" as attribute::Key)
// NetHostCarrierMccKey is the attribute Key conforming to the
// "net.host.carrier.mcc" semantic conventions. It represents the mobile
// carrier country code.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '310'
export const NET_HOST_CARRIER_MCC_KEY = ("net.host.carrier.mcc" as attribute::Key)
// NetHostCarrierMncKey is the attribute Key conforming to the
// "net.host.carrier.mnc" semantic conventions. It represents the mobile
// carrier network code.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '001'
export const NET_HOST_CARRIER_MNC_KEY = ("net.host.carrier.mnc" as attribute::Key)
// NetHostCarrierIccKey is the attribute Key conforming to the
// "net.host.carrier.icc" semantic conventions. It represents the ISO
// 3166-1 alpha-2 2-character country code associated with the mobile
// carrier network.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'DE'
export const NET_HOST_CARRIER_ICC_KEY = ("net.host.carrier.icc" as attribute::Key)

// ip_tcp
export let net_transport_tcp = NET_TRANSPORT_KEY.string("ip_tcp")
// ip_udp
export let net_transport_udp = NET_TRANSPORT_KEY.string("ip_udp")
// Named or anonymous pipe. See note below
export let net_transport_pipe = NET_TRANSPORT_KEY.string("pipe")
// In-process communication
export let net_transport_in_proc = NET_TRANSPORT_KEY.string("inproc")
// Something else (non IP-based)
export let net_transport_other = NET_TRANSPORT_KEY.string("other")

// IPv4 address
export let net_sock_family_inet = NET_SOCK_FAMILY_KEY.string("inet")
// IPv6 address
export let net_sock_family_inet6 = NET_SOCK_FAMILY_KEY.string("inet6")
// Unix domain socket path
export let net_sock_family_unix = NET_SOCK_FAMILY_KEY.string("unix")

// wifi
export let net_host_connection_type_wifi = NET_HOST_CONNECTION_TYPE_KEY.string("wifi")
// wired
export let net_host_connection_type_wired = NET_HOST_CONNECTION_TYPE_KEY.string("wired")
// cell
export let net_host_connection_type_cell = NET_HOST_CONNECTION_TYPE_KEY.string("cell")
// unavailable
export let net_host_connection_type_unavailable = NET_HOST_CONNECTION_TYPE_KEY.string("unavailable")
// unknown
export let net_host_connection_type_unknown = NET_HOST_CONNECTION_TYPE_KEY.string("unknown")

// GPRS
export let net_host_connection_subtype_gprs = NET_HOST_CONNECTION_SUBTYPE_KEY.string("gprs")
// EDGE
export let net_host_connection_subtype_edge = NET_HOST_CONNECTION_SUBTYPE_KEY.string("edge")
// UMTS
export let net_host_connection_subtype_umts = NET_HOST_CONNECTION_SUBTYPE_KEY.string("umts")
// CDMA
export let net_host_connection_subtype_cdma = NET_HOST_CONNECTION_SUBTYPE_KEY.string("cdma")
// EVDO Rel. 0
export let net_host_connection_subtype_evdo0 = NET_HOST_CONNECTION_SUBTYPE_KEY.string("evdo_0")
// EVDO Rev. A
export let net_host_connection_subtype_evdo_a = NET_HOST_CONNECTION_SUBTYPE_KEY.string("evdo_a")
// CDMA2000 1XRTT
export let net_host_connection_subtype_cdma20001xrtt = NET_HOST_CONNECTION_SUBTYPE_KEY.string("cdma2000_1xrtt")
// HSDPA
export let net_host_connection_subtype_hsdpa = NET_HOST_CONNECTION_SUBTYPE_KEY.string("hsdpa")
// HSUPA
export let net_host_connection_subtype_hsupa = NET_HOST_CONNECTION_SUBTYPE_KEY.string("hsupa")
// HSPA
export let net_host_connection_subtype_hspa = NET_HOST_CONNECTION_SUBTYPE_KEY.string("hspa")
// IDEN
export let net_host_connection_subtype_iden = NET_HOST_CONNECTION_SUBTYPE_KEY.string("iden")
// EVDO Rev. B
export let net_host_connection_subtype_evdo_b = NET_HOST_CONNECTION_SUBTYPE_KEY.string("evdo_b")
// LTE
export let net_host_connection_subtype_lte = NET_HOST_CONNECTION_SUBTYPE_KEY.string("lte")
// EHRPD
export let net_host_connection_subtype_ehrpd = NET_HOST_CONNECTION_SUBTYPE_KEY.string("ehrpd")
// HSPAP
export let net_host_connection_subtype_hspap = NET_HOST_CONNECTION_SUBTYPE_KEY.string("hspap")
// GSM
export let net_host_connection_subtype_gsm = NET_HOST_CONNECTION_SUBTYPE_KEY.string("gsm")
// TD-SCDMA
export let net_host_connection_subtype_td_scdma = NET_HOST_CONNECTION_SUBTYPE_KEY.string("td_scdma")
// IWLAN
export let net_host_connection_subtype_iwlan = NET_HOST_CONNECTION_SUBTYPE_KEY.string("iwlan")
// 5G NR (New Radio)
export let net_host_connection_subtype_nr = NET_HOST_CONNECTION_SUBTYPE_KEY.string("nr")
// 5G NRNSA (New Radio Non-Standalone)
export let net_host_connection_subtype_nrnsa = NET_HOST_CONNECTION_SUBTYPE_KEY.string("nrnsa")
// LTE CA
export let net_host_connection_subtype_lte_ca = NET_HOST_CONNECTION_SUBTYPE_KEY.string("lte_ca")

// NetAppProtocolName returns an attribute KeyValue conforming to the
// "net.app.protocol.name" semantic conventions. It represents the application
// layer protocol used. The value SHOULD be normalized to lowercase.
export function net_app_protocol_name(val: string) -> attribute::KeyValue {
    return NET_APP_PROTOCOL_NAME_KEY.string(val)
}

// NetAppProtocolVersion returns an attribute KeyValue conforming to the
// "net.app.protocol.version" semantic conventions. It represents the version
// of the application layer protocol used. See note below.
export function net_app_protocol_version(val: string) -> attribute::KeyValue {
    return NET_APP_PROTOCOL_VERSION_KEY.string(val)
}

// NetSockPeerName returns an attribute KeyValue conforming to the
// "net.sock.peer.name" semantic conventions. It represents the remote socket
// peer name.
export function net_sock_peer_name(val: string) -> attribute::KeyValue {
    return NET_SOCK_PEER_NAME_KEY.string(val)
}

// NetSockPeerAddr returns an attribute KeyValue conforming to the
// "net.sock.peer.addr" semantic conventions. It represents the remote socket
// peer address: IPv4 or IPv6 for internet protocols, path for local
// communication,
// [etc](https://man7.org/linux/man-pages/man7/address_families.7.html).
export function net_sock_peer_addr(val: string) -> attribute::KeyValue {
    return NET_SOCK_PEER_ADDR_KEY.string(val)
}

// NetSockPeerPort returns an attribute KeyValue conforming to the
// "net.sock.peer.port" semantic conventions. It represents the remote socket
// peer port.
export function net_sock_peer_port(val: integer) -> attribute::KeyValue {
    return NET_SOCK_PEER_PORT_KEY.int(val)
}

// NetPeerName returns an attribute KeyValue conforming to the
// "net.peer.name" semantic conventions. It represents the logical remote
// hostname, see note below.
export function net_peer_name(val: string) -> attribute::KeyValue {
    return NET_PEER_NAME_KEY.string(val)
}

// NetPeerPort returns an attribute KeyValue conforming to the
// "net.peer.port" semantic conventions. It represents the logical remote port
// number
export function net_peer_port(val: integer) -> attribute::KeyValue {
    return NET_PEER_PORT_KEY.int(val)
}

// NetHostName returns an attribute KeyValue conforming to the
// "net.host.name" semantic conventions. It represents the logical local
// hostname or similar, see note below.
export function net_host_name(val: string) -> attribute::KeyValue {
    return NET_HOST_NAME_KEY.string(val)
}

// NetHostPort returns an attribute KeyValue conforming to the
// "net.host.port" semantic conventions. It represents the logical local port
// number, preferably the one that the peer used to connect
export function net_host_port(val: integer) -> attribute::KeyValue {
    return NET_HOST_PORT_KEY.int(val)
}

// NetSockHostAddr returns an attribute KeyValue conforming to the
// "net.sock.host.addr" semantic conventions. It represents the local socket
// address. Useful in case of a multi-IP host.
export function net_sock_host_addr(val: string) -> attribute::KeyValue {
    return NET_SOCK_HOST_ADDR_KEY.string(val)
}

// NetSockHostPort returns an attribute KeyValue conforming to the
// "net.sock.host.port" semantic conventions. It represents the local socket
// port number.
export function net_sock_host_port(val: integer) -> attribute::KeyValue {
    return NET_SOCK_HOST_PORT_KEY.int(val)
}

// NetHostCarrierName returns an attribute KeyValue conforming to the
// "net.host.carrier.name" semantic conventions. It represents the name of the
// mobile carrier.
export function net_host_carrier_name(val: string) -> attribute::KeyValue {
    return NET_HOST_CARRIER_NAME_KEY.string(val)
}

// NetHostCarrierMcc returns an attribute KeyValue conforming to the
// "net.host.carrier.mcc" semantic conventions. It represents the mobile
// carrier country code.
export function net_host_carrier_mcc(val: string) -> attribute::KeyValue {
    return NET_HOST_CARRIER_MCC_KEY.string(val)
}

// NetHostCarrierMnc returns an attribute KeyValue conforming to the
// "net.host.carrier.mnc" semantic conventions. It represents the mobile
// carrier network code.
export function net_host_carrier_mnc(val: string) -> attribute::KeyValue {
    return NET_HOST_CARRIER_MNC_KEY.string(val)
}

// NetHostCarrierIcc returns an attribute KeyValue conforming to the
// "net.host.carrier.icc" semantic conventions. It represents the ISO 3166-1
// alpha-2 2-character country code associated with the mobile carrier network.
export function net_host_carrier_icc(val: string) -> attribute::KeyValue {
    return NET_HOST_CARRIER_ICC_KEY.string(val)
}

// Operations that access some remote service.
// PeerServiceKey is the attribute Key conforming to the "peer.service"
// semantic conventions. It represents the
// [`service.name`](../../resource/semantic_conventions/README.md#service)
// of the remote service. SHOULD be equal to the actual `service.name`
// resource attribute of the remote service if any.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'AuthTokenCache'
export const PEER_SERVICE_KEY = ("peer.service" as attribute::Key)

// PeerService returns an attribute KeyValue conforming to the
// "peer.service" semantic conventions. It represents the
// [`service.name`](../../resource/semantic_conventions/README.md#service) of
// the remote service. SHOULD be equal to the actual `service.name` resource
// attribute of the remote service if any.
export function peer_service(val: string) -> attribute::KeyValue {
    return PEER_SERVICE_KEY.string(val)
}

// These attributes may be used for any operation with an authenticated and/or
// authorized enduser.
// EnduserIDKey is the attribute Key conforming to the "enduser.id"
// semantic conventions. It represents the username or client_id extracted
// from the access token or
// [Authorization](https://tools.ietf.org/html/rfc7235#section-4.2) header
// in the inbound request from outside the system.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'username'
export const ENDUSER_ID_KEY = ("enduser.id" as attribute::Key)
// EnduserRoleKey is the attribute Key conforming to the "enduser.role"
// semantic conventions. It represents the actual/assumed role the client
// is making the request under extracted from token or application security
// context.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'admin'
export const ENDUSER_ROLE_KEY = ("enduser.role" as attribute::Key)
// EnduserScopeKey is the attribute Key conforming to the "enduser.scope"
// semantic conventions. It represents the scopes or granted authorities
// the client currently possesses extracted from token or application
// security context. The value would come from the scope associated with an
// [OAuth 2.0 Access
// Token](https://tools.ietf.org/html/rfc6749#section-3.3) or an attribute
// value in a [SAML 2.0
// Assertion](http://docs.oasis-open.org/security/saml/Post2.0/sstc-saml-tech-overview-2.0.html).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'read:message, write:files'
export const ENDUSER_SCOPE_KEY = ("enduser.scope" as attribute::Key)

// EnduserID returns an attribute KeyValue conforming to the "enduser.id"
// semantic conventions. It represents the username or client_id extracted from
// the access token or
// [Authorization](https://tools.ietf.org/html/rfc7235#section-4.2) header in
// the inbound request from outside the system.
export function enduser_id(val: string) -> attribute::KeyValue {
    return ENDUSER_ID_KEY.string(val)
}

// EnduserRole returns an attribute KeyValue conforming to the
// "enduser.role" semantic conventions. It represents the actual/assumed role
// the client is making the request under extracted from token or application
// security context.
export function enduser_role(val: string) -> attribute::KeyValue {
    return ENDUSER_ROLE_KEY.string(val)
}

// EnduserScope returns an attribute KeyValue conforming to the
// "enduser.scope" semantic conventions. It represents the scopes or granted
// authorities the client currently possesses extracted from token or
// application security context. The value would come from the scope associated
// with an [OAuth 2.0 Access
// Token](https://tools.ietf.org/html/rfc6749#section-3.3) or an attribute
// value in a [SAML 2.0
// Assertion](http://docs.oasis-open.org/security/saml/Post2.0/sstc-saml-tech-overview-2.0.html).
export function enduser_scope(val: string) -> attribute::KeyValue {
    return ENDUSER_SCOPE_KEY.string(val)
}

// These attributes may be used for any operation to store information about a
// thread that started a span.
// ThreadIDKey is the attribute Key conforming to the "thread.id" semantic
// conventions. It represents the current "managed" thread ID (as opposed
// to OS thread ID).
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 42
export const THREAD_ID_KEY = ("thread.id" as attribute::Key)
// ThreadNameKey is the attribute Key conforming to the "thread.name"
// semantic conventions. It represents the current thread name.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'main'
export const THREAD_NAME_KEY = ("thread.name" as attribute::Key)

// ThreadID returns an attribute KeyValue conforming to the "thread.id"
// semantic conventions. It represents the current "managed" thread ID (as
// opposed to OS thread ID).
export function thread_id(val: integer) -> attribute::KeyValue {
    return THREAD_ID_KEY.int(val)
}

// ThreadName returns an attribute KeyValue conforming to the "thread.name"
// semantic conventions. It represents the current thread name.
export function thread_name(val: string) -> attribute::KeyValue {
    return THREAD_NAME_KEY.string(val)
}

// These attributes allow to report this unit of code and therefore to provide
// more context about the span.
// CodeFunctionKey is the attribute Key conforming to the "code.function"
// semantic conventions. It represents the method or function name, or
// equivalent (usually rightmost part of the code unit's name).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'serveRequest'
export const CODE_FUNCTION_KEY = ("code.function" as attribute::Key)
// CodeNamespaceKey is the attribute Key conforming to the "code.namespace"
// semantic conventions. It represents the "namespace" within which
// `code.function` is defined. Usually the qualified class or module name,
// such that `code.namespace` + some separator + `code.function` form a
// unique identifier for the code unit.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'com.example.MyHTTPService'
export const CODE_NAMESPACE_KEY = ("code.namespace" as attribute::Key)
// CodeFilepathKey is the attribute Key conforming to the "code.filepath"
// semantic conventions. It represents the source code file name that
// identifies the code unit as uniquely as possible (preferably an absolute
// file path).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '/usr/local/MyApplication/content_root/app/index.php'
export const CODE_FILEPATH_KEY = ("code.filepath" as attribute::Key)
// CodeLineNumberKey is the attribute Key conforming to the "code.lineno"
// semantic conventions. It represents the line number in `code.filepath`
// best representing the operation. It SHOULD point within the code unit
// named in `code.function`.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 42
export const CODE_LINE_NUMBER_KEY = ("code.lineno" as attribute::Key)
// CodeColumnKey is the attribute Key conforming to the "code.column"
// semantic conventions. It represents the column number in `code.filepath`
// best representing the operation. It SHOULD point within the code unit
// named in `code.function`.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 16
export const CODE_COLUMN_KEY = ("code.column" as attribute::Key)

// CodeFunction returns an attribute KeyValue conforming to the
// "code.function" semantic conventions. It represents the method or function
// name, or equivalent (usually rightmost part of the code unit's name).
export function code_function(val: string) -> attribute::KeyValue {
    return CODE_FUNCTION_KEY.string(val)
}

// CodeNamespace returns an attribute KeyValue conforming to the
// "code.namespace" semantic conventions. It represents the "namespace" within
// which `code.function` is defined. Usually the qualified class or module
// name, such that `code.namespace` + some separator + `code.function` form a
// unique identifier for the code unit.
export function code_namespace(val: string) -> attribute::KeyValue {
    return CODE_NAMESPACE_KEY.string(val)
}

// CodeFilepath returns an attribute KeyValue conforming to the
// "code.filepath" semantic conventions. It represents the source code file
// name that identifies the code unit as uniquely as possible (preferably an
// absolute file path).
export function code_filepath(val: string) -> attribute::KeyValue {
    return CODE_FILEPATH_KEY.string(val)
}

// CodeLineNumber returns an attribute KeyValue conforming to the "code.lineno"
// semantic conventions. It represents the line number in `code.filepath` best
// representing the operation. It SHOULD point within the code unit named in
// `code.function`.
export function code_line_number(val: integer) -> attribute::KeyValue {
    return CODE_LINE_NUMBER_KEY.int(val)
}

// CodeColumn returns an attribute KeyValue conforming to the "code.column"
// semantic conventions. It represents the column number in `code.filepath`
// best representing the operation. It SHOULD point within the code unit named
// in `code.function`.
export function code_column(val: integer) -> attribute::KeyValue {
    return CODE_COLUMN_KEY.int(val)
}

// Semantic conventions for HTTP client and server Spans.
// HTTPMethodKey is the attribute Key conforming to the "http.method"
// semantic conventions. It represents the hTTP request method.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'GET', 'POST', 'HEAD'
export const HTTP_METHOD_KEY = ("http.method" as attribute::Key)
// HTTPStatusCodeKey is the attribute Key conforming to the
// "http.status_code" semantic conventions. It represents the [HTTP
// response status code](https://tools.ietf.org/html/rfc7231#section-6).
//
// Type: int
// RequirementLevel: ConditionallyRequired (If and only if one was
// received/sent.)
// Stability: stable
// Examples: 200
export const HTTP_STATUS_CODE_KEY = ("http.status_code" as attribute::Key)
// HTTPFlavorKey is the attribute Key conforming to the "http.flavor"
// semantic conventions. It represents the kind of HTTP protocol used.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Note: If `net.transport` is not specified, it can be assumed to be
// `IP.TCP` except if `http.flavor` is `QUIC`, in which case `IP.UDP` is
// assumed.
export const HTTP_FLAVOR_KEY = ("http.flavor" as attribute::Key)
// HTTPUserAgentKey is the attribute Key conforming to the
// "http.user_agent" semantic conventions. It represents the value of the
// [HTTP
// User-Agent](https://www.rfc-editor.org/rfc/rfc9110.html#field.user-agent)
// header sent by the client.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'CERN-LineMode/2.15 libwww/2.17b3'
export const HTTP_USER_AGENT_KEY = ("http.user_agent" as attribute::Key)
// HTTPRequestContentLengthKey is the attribute Key conforming to the
// "http.request_content_length" semantic conventions. It represents the
// size of the request payload body in bytes. This is the number of bytes
// transferred excluding headers and is often, but not always, present as
// the
// [Content-Length](https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length)
// header. For requests using transport encoding, this should be the
// compressed size.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 3495
export const HTTP_REQUEST_CONTENT_LENGTH_KEY = ("http.request_content_length" as attribute::Key)
// HTTPResponseContentLengthKey is the attribute Key conforming to the
// "http.response_content_length" semantic conventions. It represents the
// size of the response payload body in bytes. This is the number of bytes
// transferred excluding headers and is often, but not always, present as
// the
// [Content-Length](https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length)
// header. For requests using transport encoding, this should be the
// compressed size.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 3495
export const HTTP_RESPONSE_CONTENT_LENGTH_KEY = ("http.response_content_length" as attribute::Key)

// HTTP/1.0
export let http_flavor_http10 = HTTP_FLAVOR_KEY.string("1.0")
// HTTP/1.1
export let http_flavor_http11 = HTTP_FLAVOR_KEY.string("1.1")
// HTTP/2
export let http_flavor_http20 = HTTP_FLAVOR_KEY.string("2.0")
// HTTP/3
export let http_flavor_http30 = HTTP_FLAVOR_KEY.string("3.0")
// SPDY protocol
export let http_flavor_spdy = HTTP_FLAVOR_KEY.string("SPDY")
// QUIC protocol
export let http_flavor_quic = HTTP_FLAVOR_KEY.string("QUIC")

// HTTPMethod returns an attribute KeyValue conforming to the "http.method"
// semantic conventions. It represents the hTTP request method.
export function http_method(val: string) -> attribute::KeyValue {
    return HTTP_METHOD_KEY.string(val)
}

// HTTPStatusCode returns an attribute KeyValue conforming to the
// "http.status_code" semantic conventions. It represents the [HTTP response
// status code](https://tools.ietf.org/html/rfc7231#section-6).
export function http_status_code(val: integer) -> attribute::KeyValue {
    return HTTP_STATUS_CODE_KEY.int(val)
}

// HTTPUserAgent returns an attribute KeyValue conforming to the
// "http.user_agent" semantic conventions. It represents the value of the [HTTP
// User-Agent](https://www.rfc-editor.org/rfc/rfc9110.html#field.user-agent)
// header sent by the client.
export function http_user_agent(val: string) -> attribute::KeyValue {
    return HTTP_USER_AGENT_KEY.string(val)
}

// HTTPRequestContentLength returns an attribute KeyValue conforming to the
// "http.request_content_length" semantic conventions. It represents the size
// of the request payload body in bytes. This is the number of bytes
// transferred excluding headers and is often, but not always, present as the
// [Content-Length](https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length)
// header. For requests using transport encoding, this should be the compressed
// size.
export function http_request_content_length(val: integer) -> attribute::KeyValue {
    return HTTP_REQUEST_CONTENT_LENGTH_KEY.int(val)
}

// HTTPResponseContentLength returns an attribute KeyValue conforming to the
// "http.response_content_length" semantic conventions. It represents the size
// of the response payload body in bytes. This is the number of bytes
// transferred excluding headers and is often, but not always, present as the
// [Content-Length](https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length)
// header. For requests using transport encoding, this should be the compressed
// size.
export function http_response_content_length(val: integer) -> attribute::KeyValue {
    return HTTP_RESPONSE_CONTENT_LENGTH_KEY.int(val)
}

// Semantic Convention for HTTP Client
// HTTPURLKey is the attribute Key conforming to the "http.url" semantic
// conventions. It represents the full HTTP request URL in the form
// `scheme://host[:port]/path?query[#fragment]`. Usually the fragment is
// not transmitted over HTTP, but if it is known, it should be included
// nevertheless.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'https://www.foo.bar/search?q=OpenTelemetry#SemConv'
// Note: `http.url` MUST NOT contain credentials passed via URL in form of
// `https://username:password@www.example.com/`. In such case the
// attribute's value should be `https://www.example.com/`.
export const HTTPURL_KEY = ("http.url" as attribute::Key)
// HTTPResendCountKey is the attribute Key conforming to the
// "http.resend_count" semantic conventions. It represents the ordinal
// number of request resending attempt (for any reason, including
// redirects).
//
// Type: int
// RequirementLevel: Recommended (if and only if request was retried.)
// Stability: stable
// Examples: 3
// Note: The resend count SHOULD be updated each time an HTTP request gets
// resent by the client, regardless of what was the cause of the resending
// (e.g. redirection, authorization failure, 503 Server Unavailable,
// network issues, or any other).
export const HTTP_RESEND_COUNT_KEY = ("http.resend_count" as attribute::Key)

// HTTPURL returns an attribute KeyValue conforming to the "http.url"
// semantic conventions. It represents the full HTTP request URL in the form
// `scheme://host[:port]/path?query[#fragment]`. Usually the fragment is not
// transmitted over HTTP, but if it is known, it should be included
// nevertheless.
export function httpurl(val: string) -> attribute::KeyValue {
    return HTTPURL_KEY.string(val)
}

// HTTPResendCount returns an attribute KeyValue conforming to the
// "http.resend_count" semantic conventions. It represents the ordinal number
// of request resending attempt (for any reason, including redirects).
export function http_resend_count(val: integer) -> attribute::KeyValue {
    return HTTP_RESEND_COUNT_KEY.int(val)
}

// Semantic Convention for HTTP Server
// HTTPSchemeKey is the attribute Key conforming to the "http.scheme"
// semantic conventions. It represents the URI scheme identifying the used
// protocol.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'http', 'https'
export const HTTP_SCHEME_KEY = ("http.scheme" as attribute::Key)
// HTTPTargetKey is the attribute Key conforming to the "http.target"
// semantic conventions. It represents the full request target as passed in
// a HTTP request line or equivalent.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: '/path/12314/?q=ddds'
export const HTTP_TARGET_KEY = ("http.target" as attribute::Key)
// HTTPRouteKey is the attribute Key conforming to the "http.route"
// semantic conventions. It represents the matched route (path template in
// the format used by the respective server framework). See note below
//
// Type: string
// RequirementLevel: ConditionallyRequired (If and only if it's available)
// Stability: stable
// Examples: '/users/:userID?', '{controller}/{action}/{id?}'
// Note: 'http.route' MUST NOT be populated when this is not supported by
// the HTTP server framework as the route attribute should have
// low-cardinality and the URI path can NOT substitute it.
export const HTTP_ROUTE_KEY = ("http.route" as attribute::Key)
// HTTPClientIPKey is the attribute Key conforming to the "http.client_ip"
// semantic conventions. It represents the IP address of the original
// client behind all proxies, if known (e.g. from
// [X-Forwarded-For](https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/X-Forwarded-For)).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '83.164.160.102'
// Note: This is not necessarily the same as `net.sock.peer.addr`, which
// would
// identify the network-level peer, which may be a proxy.
//
// This attribute should be set when a source of information different
// from the one used for `net.sock.peer.addr`, is available even if that
// other
// source just confirms the same value as `net.sock.peer.addr`.
// Rationale: For `net.sock.peer.addr`, one typically does not know if it
// comes from a proxy, reverse proxy, or the actual client. Setting
// `http.client_ip` when it's the same as `net.sock.peer.addr` means that
// one is at least somewhat confident that the address is not that of
// the closest proxy.
export const HTTP_CLIENT_IP_KEY = ("http.client_ip" as attribute::Key)

// HTTPScheme returns an attribute KeyValue conforming to the "http.scheme"
// semantic conventions. It represents the URI scheme identifying the used
// protocol.
export function http_scheme(val: string) -> attribute::KeyValue {
    return HTTP_SCHEME_KEY.string(val)
}

// HTTPTarget returns an attribute KeyValue conforming to the "http.target"
// semantic conventions. It represents the full request target as passed in a
// HTTP request line or equivalent.
export function http_target(val: string) -> attribute::KeyValue {
    return HTTP_TARGET_KEY.string(val)
}

// HTTPRoute returns an attribute KeyValue conforming to the "http.route"
// semantic conventions. It represents the matched route (path template in the
// format used by the respective server framework). See note below
export function http_route(val: string) -> attribute::KeyValue {
    return HTTP_ROUTE_KEY.string(val)
}

// HTTPClientIP returns an attribute KeyValue conforming to the
// "http.client_ip" semantic conventions. It represents the IP address of the
// original client behind all proxies, if known (e.g. from
// [X-Forwarded-For](https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/X-Forwarded-For)).
export function http_client_ip(val: string) -> attribute::KeyValue {
    return HTTP_CLIENT_IP_KEY.string(val)
}

// Attributes that exist for multiple DynamoDB request types.
// AWSDynamoDBTableNamesKey is the attribute Key conforming to the
// "aws.dynamodb.table_names" semantic conventions. It represents the keys
// in the `RequestItems` object field.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Users', 'Cats'
export const AWS_DYNAMO_DB_TABLE_NAMES_KEY = ("aws.dynamodb.table_names" as attribute::Key)
// AWSDynamoDBConsumedCapacityKey is the attribute Key conforming to the
// "aws.dynamodb.consumed_capacity" semantic conventions. It represents the
// JSON-serialized value of each item in the `ConsumedCapacity` response
// field.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: '{ "CapacityUnits": number, "GlobalSecondaryIndexes": {
// "string" : { "CapacityUnits": number, "ReadCapacityUnits": number,
// "WriteCapacityUnits": number } }, "LocalSecondaryIndexes": { "string" :
// { "CapacityUnits": number, "ReadCapacityUnits": number,
// "WriteCapacityUnits": number } }, "ReadCapacityUnits": number, "Table":
// { "CapacityUnits": number, "ReadCapacityUnits": number,
// "WriteCapacityUnits": number }, "TableName": "string",
// "WriteCapacityUnits": number }'
export const AWS_DYNAMO_DB_CONSUMED_CAPACITY_KEY = ("aws.dynamodb.consumed_capacity" as attribute::Key)
// AWSDynamoDBItemCollectionMetricsKey is the attribute Key conforming to
// the "aws.dynamodb.item_collection_metrics" semantic conventions. It
// represents the JSON-serialized value of the `ItemCollectionMetrics`
// response field.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '{ "string" : [ { "ItemCollectionKey": { "string" : { "B":
// blob, "BOOL": boolean, "BS": [ blob ], "L": [ "AttributeValue" ], "M": {
// "string" : "AttributeValue" }, "N": "string", "NS": [ "string" ],
// "NULL": boolean, "S": "string", "SS": [ "string" ] } },
// "SizeEstimateRangeGB": [ number ] } ] }'
export const AWS_DYNAMO_DB_ITEM_COLLECTION_METRICS_KEY = ("aws.dynamodb.item_collection_metrics" as attribute::Key)
// AWSDynamoDBProvisionedReadCapacityKey is the attribute Key conforming to
// the "aws.dynamodb.provisioned_read_capacity" semantic conventions. It
// represents the value of the `ProvisionedThroughput.ReadCapacityUnits`
// request parameter.
//
// Type: double
// RequirementLevel: Optional
// Stability: stable
// Examples: 1.0, 2.0
export const AWS_DYNAMO_DB_PROVISIONED_READ_CAPACITY_KEY = ("aws.dynamodb.provisioned_read_capacity" as attribute::Key)
// AWSDynamoDBProvisionedWriteCapacityKey is the attribute Key conforming
// to the "aws.dynamodb.provisioned_write_capacity" semantic conventions.
// It represents the value of the
// `ProvisionedThroughput.WriteCapacityUnits` request parameter.
//
// Type: double
// RequirementLevel: Optional
// Stability: stable
// Examples: 1.0, 2.0
export const AWS_DYNAMO_DB_PROVISIONED_WRITE_CAPACITY_KEY = ("aws.dynamodb.provisioned_write_capacity" as attribute::Key)
// AWSDynamoDBConsistentReadKey is the attribute Key conforming to the
// "aws.dynamodb.consistent_read" semantic conventions. It represents the
// value of the `ConsistentRead` request parameter.
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const AWS_DYNAMO_DB_CONSISTENT_READ_KEY = ("aws.dynamodb.consistent_read" as attribute::Key)
// AWSDynamoDBProjectionKey is the attribute Key conforming to the
// "aws.dynamodb.projection" semantic conventions. It represents the value
// of the `ProjectionExpression` request parameter.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Title', 'Title, Price, Color', 'Title, Description,
// RelatedItems, ProductReviews'
export const AWS_DYNAMO_DB_PROJECTION_KEY = ("aws.dynamodb.projection" as attribute::Key)
// AWSDynamoDBLimitKey is the attribute Key conforming to the
// "aws.dynamodb.limit" semantic conventions. It represents the value of
// the `Limit` request parameter.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 10
export const AWS_DYNAMO_DB_LIMIT_KEY = ("aws.dynamodb.limit" as attribute::Key)
// AWSDynamoDBAttributesToGetKey is the attribute Key conforming to the
// "aws.dynamodb.attributes_to_get" semantic conventions. It represents the
// value of the `AttributesToGet` request parameter.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: 'lives', 'id'
export const AWS_DYNAMO_DB_ATTRIBUTES_TO_GET_KEY = ("aws.dynamodb.attributes_to_get" as attribute::Key)
// AWSDynamoDBIndexNameKey is the attribute Key conforming to the
// "aws.dynamodb.index_name" semantic conventions. It represents the value
// of the `IndexName` request parameter.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'name_to_group'
export const AWS_DYNAMO_DB_INDEX_NAME_KEY = ("aws.dynamodb.index_name" as attribute::Key)
// AWSDynamoDBSelectKey is the attribute Key conforming to the
// "aws.dynamodb.select" semantic conventions. It represents the value of
// the `Select` request parameter.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'ALL_ATTRIBUTES', 'COUNT'
export const AWS_DYNAMO_DB_SELECT_KEY = ("aws.dynamodb.select" as attribute::Key)

// AWSDynamoDBTableNames returns an attribute KeyValue conforming to the
// "aws.dynamodb.table_names" semantic conventions. It represents the keys in
// the `RequestItems` object field.
export function aws_dynamo_db_table_names(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_TABLE_NAMES_KEY.string_slice(val)
}

// AWSDynamoDBConsumedCapacity returns an attribute KeyValue conforming to
// the "aws.dynamodb.consumed_capacity" semantic conventions. It represents the
// JSON-serialized value of each item in the `ConsumedCapacity` response field.
export function aws_dynamo_db_consumed_capacity(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_CONSUMED_CAPACITY_KEY.string_slice(val)
}

// AWSDynamoDBItemCollectionMetrics returns an attribute KeyValue conforming
// to the "aws.dynamodb.item_collection_metrics" semantic conventions. It
// represents the JSON-serialized value of the `ItemCollectionMetrics` response
// field.
export function aws_dynamo_db_item_collection_metrics(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_ITEM_COLLECTION_METRICS_KEY.string(val)
}

// AWSDynamoDBProvisionedReadCapacity returns an attribute KeyValue
// conforming to the "aws.dynamodb.provisioned_read_capacity" semantic
// conventions. It represents the value of the
// `ProvisionedThroughput.ReadCapacityUnits` request parameter.
export function aws_dynamo_db_provisioned_read_capacity(val: float) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_PROVISIONED_READ_CAPACITY_KEY.float64(val)
}

// AWSDynamoDBProvisionedWriteCapacity returns an attribute KeyValue
// conforming to the "aws.dynamodb.provisioned_write_capacity" semantic
// conventions. It represents the value of the
// `ProvisionedThroughput.WriteCapacityUnits` request parameter.
export function aws_dynamo_db_provisioned_write_capacity(val: float) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_PROVISIONED_WRITE_CAPACITY_KEY.float64(val)
}

// AWSDynamoDBConsistentRead returns an attribute KeyValue conforming to the
// "aws.dynamodb.consistent_read" semantic conventions. It represents the value
// of the `ConsistentRead` request parameter.
export function aws_dynamo_db_consistent_read(val: boolean) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_CONSISTENT_READ_KEY.bool(val)
}

// AWSDynamoDBProjection returns an attribute KeyValue conforming to the
// "aws.dynamodb.projection" semantic conventions. It represents the value of
// the `ProjectionExpression` request parameter.
export function aws_dynamo_db_projection(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_PROJECTION_KEY.string(val)
}

// AWSDynamoDBLimit returns an attribute KeyValue conforming to the
// "aws.dynamodb.limit" semantic conventions. It represents the value of the
// `Limit` request parameter.
export function aws_dynamo_db_limit(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_LIMIT_KEY.int(val)
}

// AWSDynamoDBAttributesToGet returns an attribute KeyValue conforming to
// the "aws.dynamodb.attributes_to_get" semantic conventions. It represents the
// value of the `AttributesToGet` request parameter.
export function aws_dynamo_db_attributes_to_get(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_ATTRIBUTES_TO_GET_KEY.string_slice(val)
}

// AWSDynamoDBIndexName returns an attribute KeyValue conforming to the
// "aws.dynamodb.index_name" semantic conventions. It represents the value of
// the `IndexName` request parameter.
export function aws_dynamo_db_index_name(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_INDEX_NAME_KEY.string(val)
}

// AWSDynamoDBSelect returns an attribute KeyValue conforming to the
// "aws.dynamodb.select" semantic conventions. It represents the value of the
// `Select` request parameter.
export function aws_dynamo_db_select(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SELECT_KEY.string(val)
}

// DynamoDB.CreateTable
// AWSDynamoDBGlobalSecondaryIndexesKey is the attribute Key conforming to
// the "aws.dynamodb.global_secondary_indexes" semantic conventions. It
// represents the JSON-serialized value of each item of the
// `GlobalSecondaryIndexes` request field
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: '{ "IndexName": "string", "KeySchema": [ { "AttributeName":
// "string", "KeyType": "string" } ], "Projection": { "NonKeyAttributes": [
// "string" ], "ProjectionType": "string" }, "ProvisionedThroughput": {
// "ReadCapacityUnits": number, "WriteCapacityUnits": number } }'
export const AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEXES_KEY = ("aws.dynamodb.global_secondary_indexes" as attribute::Key)
// AWSDynamoDBLocalSecondaryIndexesKey is the attribute Key conforming to
// the "aws.dynamodb.local_secondary_indexes" semantic conventions. It
// represents the JSON-serialized value of each item of the
// `LocalSecondaryIndexes` request field.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: '{ "IndexARN": "string", "IndexName": "string",
// "IndexSizeBytes": number, "ItemCount": number, "KeySchema": [ {
// "AttributeName": "string", "KeyType": "string" } ], "Projection": {
// "NonKeyAttributes": [ "string" ], "ProjectionType": "string" } }'
export const AWS_DYNAMO_DB_LOCAL_SECONDARY_INDEXES_KEY = ("aws.dynamodb.local_secondary_indexes" as attribute::Key)

// AWSDynamoDBGlobalSecondaryIndexes returns an attribute KeyValue
// conforming to the "aws.dynamodb.global_secondary_indexes" semantic
// conventions. It represents the JSON-serialized value of each item of the
// `GlobalSecondaryIndexes` request field
export function aws_dynamo_db_global_secondary_indexes(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEXES_KEY.string_slice(val)
}

// AWSDynamoDBLocalSecondaryIndexes returns an attribute KeyValue conforming
// to the "aws.dynamodb.local_secondary_indexes" semantic conventions. It
// represents the JSON-serialized value of each item of the
// `LocalSecondaryIndexes` request field.
export function aws_dynamo_db_local_secondary_indexes(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_LOCAL_SECONDARY_INDEXES_KEY.string_slice(val)
}

// DynamoDB.ListTables
// AWSDynamoDBExclusiveStartTableKey is the attribute Key conforming to the
// "aws.dynamodb.exclusive_start_table" semantic conventions. It represents
// the value of the `ExclusiveStartTableName` request parameter.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Users', 'CatsTable'
export const AWS_DYNAMO_DB_EXCLUSIVE_START_TABLE_KEY = ("aws.dynamodb.exclusive_start_table" as attribute::Key)
// AWSDynamoDBTableCountKey is the attribute Key conforming to the
// "aws.dynamodb.table_count" semantic conventions. It represents the the
// number of items in the `TableNames` response parameter.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 20
export const AWS_DYNAMO_DB_TABLE_COUNT_KEY = ("aws.dynamodb.table_count" as attribute::Key)

// AWSDynamoDBExclusiveStartTable returns an attribute KeyValue conforming
// to the "aws.dynamodb.exclusive_start_table" semantic conventions. It
// represents the value of the `ExclusiveStartTableName` request parameter.
export function aws_dynamo_db_exclusive_start_table(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_EXCLUSIVE_START_TABLE_KEY.string(val)
}

// AWSDynamoDBTableCount returns an attribute KeyValue conforming to the
// "aws.dynamodb.table_count" semantic conventions. It represents the the
// number of items in the `TableNames` response parameter.
export function aws_dynamo_db_table_count(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_TABLE_COUNT_KEY.int(val)
}

// DynamoDB.Query
// AWSDynamoDBScanForwardKey is the attribute Key conforming to the
// "aws.dynamodb.scan_forward" semantic conventions. It represents the
// value of the `ScanIndexForward` request parameter.
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const AWS_DYNAMO_DB_SCAN_FORWARD_KEY = ("aws.dynamodb.scan_forward" as attribute::Key)

// AWSDynamoDBScanForward returns an attribute KeyValue conforming to the
// "aws.dynamodb.scan_forward" semantic conventions. It represents the value of
// the `ScanIndexForward` request parameter.
export function aws_dynamo_db_scan_forward(val: boolean) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SCAN_FORWARD_KEY.bool(val)
}

// DynamoDB.Scan
// AWSDynamoDBSegmentKey is the attribute Key conforming to the
// "aws.dynamodb.segment" semantic conventions. It represents the value of
// the `Segment` request parameter.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 10
export const AWS_DYNAMO_DB_SEGMENT_KEY = ("aws.dynamodb.segment" as attribute::Key)
// AWSDynamoDBTotalSegmentsKey is the attribute Key conforming to the
// "aws.dynamodb.total_segments" semantic conventions. It represents the
// value of the `TotalSegments` request parameter.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 100
export const AWS_DYNAMO_DB_TOTAL_SEGMENTS_KEY = ("aws.dynamodb.total_segments" as attribute::Key)
// AWSDynamoDBCountKey is the attribute Key conforming to the
// "aws.dynamodb.count" semantic conventions. It represents the value of
// the `Count` response parameter.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 10
export const AWS_DYNAMO_DB_COUNT_KEY = ("aws.dynamodb.count" as attribute::Key)
// AWSDynamoDBScannedCountKey is the attribute Key conforming to the
// "aws.dynamodb.scanned_count" semantic conventions. It represents the
// value of the `ScannedCount` response parameter.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 50
export const AWS_DYNAMO_DB_SCANNED_COUNT_KEY = ("aws.dynamodb.scanned_count" as attribute::Key)

// AWSDynamoDBSegment returns an attribute KeyValue conforming to the
// "aws.dynamodb.segment" semantic conventions. It represents the value of the
// `Segment` request parameter.
export function aws_dynamo_db_segment(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SEGMENT_KEY.int(val)
}

// AWSDynamoDBTotalSegments returns an attribute KeyValue conforming to the
// "aws.dynamodb.total_segments" semantic conventions. It represents the value
// of the `TotalSegments` request parameter.
export function aws_dynamo_db_total_segments(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_TOTAL_SEGMENTS_KEY.int(val)
}

// AWSDynamoDBCount returns an attribute KeyValue conforming to the
// "aws.dynamodb.count" semantic conventions. It represents the value of the
// `Count` response parameter.
export function aws_dynamo_db_count(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_COUNT_KEY.int(val)
}

// AWSDynamoDBScannedCount returns an attribute KeyValue conforming to the
// "aws.dynamodb.scanned_count" semantic conventions. It represents the value
// of the `ScannedCount` response parameter.
export function aws_dynamo_db_scanned_count(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SCANNED_COUNT_KEY.int(val)
}

// DynamoDB.UpdateTable
// AWSDynamoDBAttributeDefinitionsKey is the attribute Key conforming to
// the "aws.dynamodb.attribute_definitions" semantic conventions. It
// represents the JSON-serialized value of each item in the
// `AttributeDefinitions` request field.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: '{ "AttributeName": "string", "AttributeType": "string" }'
export const AWS_DYNAMO_DB_ATTRIBUTE_DEFINITIONS_KEY = ("aws.dynamodb.attribute_definitions" as attribute::Key)
// AWSDynamoDBGlobalSecondaryIndexUpdatesKey is the attribute Key
// conforming to the "aws.dynamodb.global_secondary_index_updates" semantic
// conventions. It represents the JSON-serialized value of each item in the
// the `GlobalSecondaryIndexUpdates` request field.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: '{ "Create": { "IndexName": "string", "KeySchema": [ {
// "AttributeName": "string", "KeyType": "string" } ], "Projection": {
// "NonKeyAttributes": [ "string" ], "ProjectionType": "string" },
// "ProvisionedThroughput": { "ReadCapacityUnits": number,
// "WriteCapacityUnits": number } }'
export const AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEX_UPDATES_KEY = ("aws.dynamodb.global_secondary_index_updates" as attribute::Key)

// AWSDynamoDBAttributeDefinitions returns an attribute KeyValue conforming
// to the "aws.dynamodb.attribute_definitions" semantic conventions. It
// represents the JSON-serialized value of each item in the
// `AttributeDefinitions` request field.
export function aws_dynamo_db_attribute_definitions(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_ATTRIBUTE_DEFINITIONS_KEY.string_slice(val)
}

// AWSDynamoDBGlobalSecondaryIndexUpdates returns an attribute KeyValue
// conforming to the "aws.dynamodb.global_secondary_index_updates" semantic
// conventions. It represents the JSON-serialized value of each item in the the
// `GlobalSecondaryIndexUpdates` request field.
export function aws_dynamo_db_global_secondary_index_updates(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEX_UPDATES_KEY.string_slice(val)
}

// Semantic conventions to apply when instrumenting the GraphQL implementation.
// They map GraphQL operations to attributes on a Span.
// GraphqlOperationNameKey is the attribute Key conforming to the
// "graphql.operation.name" semantic conventions. It represents the name of
// the operation being executed.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'findBookByID'
export const GRAPHQL_OPERATION_NAME_KEY = ("graphql.operation.name" as attribute::Key)
// GraphqlOperationTypeKey is the attribute Key conforming to the
// "graphql.operation.type" semantic conventions. It represents the type of
// the operation being executed.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Examples: 'query', 'mutation', 'subscription'
export const GRAPHQL_OPERATION_TYPE_KEY = ("graphql.operation.type" as attribute::Key)
// GraphqlDocumentKey is the attribute Key conforming to the
// "graphql.document" semantic conventions. It represents the GraphQL
// document being executed.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'query findBookByID { bookByID(id: ?) { name } }'
// Note: The value may be sanitized to exclude sensitive information.
export const GRAPHQL_DOCUMENT_KEY = ("graphql.document" as attribute::Key)

// GraphQL query
export let graphql_operation_type_query = GRAPHQL_OPERATION_TYPE_KEY.string("query")
// GraphQL mutation
export let graphql_operation_type_mutation = GRAPHQL_OPERATION_TYPE_KEY.string("mutation")
// GraphQL subscription
export let graphql_operation_type_subscription = GRAPHQL_OPERATION_TYPE_KEY.string("subscription")

// GraphqlOperationName returns an attribute KeyValue conforming to the
// "graphql.operation.name" semantic conventions. It represents the name of the
// operation being executed.
export function graphql_operation_name(val: string) -> attribute::KeyValue {
    return GRAPHQL_OPERATION_NAME_KEY.string(val)
}

// GraphqlDocument returns an attribute KeyValue conforming to the
// "graphql.document" semantic conventions. It represents the GraphQL document
// being executed.
export function graphql_document(val: string) -> attribute::KeyValue {
    return GRAPHQL_DOCUMENT_KEY.string(val)
}

// Semantic convention describing per-message attributes populated on messaging
// spans or links.
// MessagingMessageIDKey is the attribute Key conforming to the
// "messaging.message.id" semantic conventions. It represents a value used
// by the messaging system as an identifier for the message, represented as
// a string.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '452a7c7c7c7048c2f887f61572b18fc2'
export const MESSAGING_MESSAGE_ID_KEY = ("messaging.message.id" as attribute::Key)
// MessagingMessageConversationIDKey is the attribute Key conforming to the
// "messaging.message.conversation_id" semantic conventions. It represents
// the [conversation ID](#conversations) identifying the conversation to
// which the message belongs, represented as a string. Sometimes called
// "Correlation ID".
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'MyConversationID'
export const MESSAGING_MESSAGE_CONVERSATION_ID_KEY = ("messaging.message.conversation_id" as attribute::Key)
// MessagingMessagePayloadSizeBytesKey is the attribute Key conforming to
// the "messaging.message.payload_size_bytes" semantic conventions. It
// represents the (uncompressed) size of the message payload in bytes. Also
// use this attribute if it is unknown whether the compressed or
// uncompressed payload size is reported.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 2738
export const MESSAGING_MESSAGE_PAYLOAD_SIZE_BYTES_KEY = ("messaging.message.payload_size_bytes" as attribute::Key)
// MessagingMessagePayloadCompressedSizeBytesKey is the attribute Key
// conforming to the "messaging.message.payload_compressed_size_bytes"
// semantic conventions. It represents the compressed size of the message
// payload in bytes.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 2048
export const MESSAGING_MESSAGE_PAYLOAD_COMPRESSED_SIZE_BYTES_KEY = ("messaging.message.payload_compressed_size_bytes" as attribute::Key)

// MessagingMessageID returns an attribute KeyValue conforming to the
// "messaging.message.id" semantic conventions. It represents a value used by
// the messaging system as an identifier for the message, represented as a
// string.
export function messaging_message_id(val: string) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_ID_KEY.string(val)
}

// MessagingMessageConversationID returns an attribute KeyValue conforming
// to the "messaging.message.conversation_id" semantic conventions. It
// represents the [conversation ID](#conversations) identifying the
// conversation to which the message belongs, represented as a string.
// Sometimes called "Correlation ID".
export function messaging_message_conversation_id(val: string) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_CONVERSATION_ID_KEY.string(val)
}

// MessagingMessagePayloadSizeBytes returns an attribute KeyValue conforming
// to the "messaging.message.payload_size_bytes" semantic conventions. It
// represents the (uncompressed) size of the message payload in bytes. Also use
// this attribute if it is unknown whether the compressed or uncompressed
// payload size is reported.
export function messaging_message_payload_size_bytes(val: integer) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_PAYLOAD_SIZE_BYTES_KEY.int(val)
}

// MessagingMessagePayloadCompressedSizeBytes returns an attribute KeyValue
// conforming to the "messaging.message.payload_compressed_size_bytes" semantic
// conventions. It represents the compressed size of the message payload in
// bytes.
export function messaging_message_payload_compressed_size_bytes(val: integer) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_PAYLOAD_COMPRESSED_SIZE_BYTES_KEY.int(val)
}

// Semantic convention for attributes that describe messaging destination on
// broker
// MessagingDestinationNameKey is the attribute Key conforming to the
// "messaging.destination.name" semantic conventions. It represents the
// message destination name
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'MyQueue', 'MyTopic'
// Note: Destination name SHOULD uniquely identify a specific queue, topic
// or other entity within the broker. If
// the broker does not have such notion, the destination name SHOULD
// uniquely identify the broker.
export const MESSAGING_DESTINATION_NAME_KEY = ("messaging.destination.name" as attribute::Key)
// MessagingDestinationKindKey is the attribute Key conforming to the
// "messaging.destination.kind" semantic conventions. It represents the
// kind of message destination
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_DESTINATION_KIND_KEY = ("messaging.destination.kind" as attribute::Key)
// MessagingDestinationTemplateKey is the attribute Key conforming to the
// "messaging.destination.template" semantic conventions. It represents the
// low cardinality representation of the messaging destination name
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '/customers/{customerID}'
// Note: Destination names could be constructed from templates. An example
// would be a destination name involving a user name or product id.
// Although the destination name in this case is of high cardinality, the
// underlying template is of low cardinality and can be effectively used
// for grouping and aggregation.
export const MESSAGING_DESTINATION_TEMPLATE_KEY = ("messaging.destination.template" as attribute::Key)
// MessagingDestinationTemporaryKey is the attribute Key conforming to the
// "messaging.destination.temporary" semantic conventions. It represents a
// boolean that is true if the message destination is temporary and might
// not exist anymore after messages are processed.
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_DESTINATION_TEMPORARY_KEY = ("messaging.destination.temporary" as attribute::Key)
// MessagingDestinationAnonymousKey is the attribute Key conforming to the
// "messaging.destination.anonymous" semantic conventions. It represents a
// boolean that is true if the message destination is anonymous (could be
// unnamed or have auto-generated name).
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_DESTINATION_ANONYMOUS_KEY = ("messaging.destination.anonymous" as attribute::Key)

// A message sent to a queue
export let messaging_destination_kind_queue = MESSAGING_DESTINATION_KIND_KEY.string("queue")
// A message sent to a topic
export let messaging_destination_kind_topic = MESSAGING_DESTINATION_KIND_KEY.string("topic")

// MessagingDestinationName returns an attribute KeyValue conforming to the
// "messaging.destination.name" semantic conventions. It represents the message
// destination name
export function messaging_destination_name(val: string) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_NAME_KEY.string(val)
}

// MessagingDestinationTemplate returns an attribute KeyValue conforming to
// the "messaging.destination.template" semantic conventions. It represents the
// low cardinality representation of the messaging destination name
export function messaging_destination_template(val: string) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_TEMPLATE_KEY.string(val)
}

// MessagingDestinationTemporary returns an attribute KeyValue conforming to
// the "messaging.destination.temporary" semantic conventions. It represents a
// boolean that is true if the message destination is temporary and might not
// exist anymore after messages are processed.
export function messaging_destination_temporary(val: boolean) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_TEMPORARY_KEY.bool(val)
}

// MessagingDestinationAnonymous returns an attribute KeyValue conforming to
// the "messaging.destination.anonymous" semantic conventions. It represents a
// boolean that is true if the message destination is anonymous (could be
// unnamed or have auto-generated name).
export function messaging_destination_anonymous(val: boolean) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_ANONYMOUS_KEY.bool(val)
}

// Semantic convention for attributes that describe messaging source on broker
// MessagingSourceNameKey is the attribute Key conforming to the
// "messaging.source.name" semantic conventions. It represents the message
// source name
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'MyQueue', 'MyTopic'
// Note: Source name SHOULD uniquely identify a specific queue, topic, or
// other entity within the broker. If
// the broker does not have such notion, the source name SHOULD uniquely
// identify the broker.
export const MESSAGING_SOURCE_NAME_KEY = ("messaging.source.name" as attribute::Key)
// MessagingSourceKindKey is the attribute Key conforming to the
// "messaging.source.kind" semantic conventions. It represents the kind of
// message source
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_SOURCE_KIND_KEY = ("messaging.source.kind" as attribute::Key)
// MessagingSourceTemplateKey is the attribute Key conforming to the
// "messaging.source.template" semantic conventions. It represents the low
// cardinality representation of the messaging source name
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '/customers/{customerID}'
// Note: Source names could be constructed from templates. An example would
// be a source name involving a user name or product id. Although the
// source name in this case is of high cardinality, the underlying template
// is of low cardinality and can be effectively used for grouping and
// aggregation.
export const MESSAGING_SOURCE_TEMPLATE_KEY = ("messaging.source.template" as attribute::Key)
// MessagingSourceTemporaryKey is the attribute Key conforming to the
// "messaging.source.temporary" semantic conventions. It represents a
// boolean that is true if the message source is temporary and might not
// exist anymore after messages are processed.
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_SOURCE_TEMPORARY_KEY = ("messaging.source.temporary" as attribute::Key)
// MessagingSourceAnonymousKey is the attribute Key conforming to the
// "messaging.source.anonymous" semantic conventions. It represents a
// boolean that is true if the message source is anonymous (could be
// unnamed or have auto-generated name).
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_SOURCE_ANONYMOUS_KEY = ("messaging.source.anonymous" as attribute::Key)

// A message received from a queue
export let messaging_source_kind_queue = MESSAGING_SOURCE_KIND_KEY.string("queue")
// A message received from a topic
export let messaging_source_kind_topic = MESSAGING_SOURCE_KIND_KEY.string("topic")

// MessagingSourceName returns an attribute KeyValue conforming to the
// "messaging.source.name" semantic conventions. It represents the message
// source name
export function messaging_source_name(val: string) -> attribute::KeyValue {
    return MESSAGING_SOURCE_NAME_KEY.string(val)
}

// MessagingSourceTemplate returns an attribute KeyValue conforming to the
// "messaging.source.template" semantic conventions. It represents the low
// cardinality representation of the messaging source name
export function messaging_source_template(val: string) -> attribute::KeyValue {
    return MESSAGING_SOURCE_TEMPLATE_KEY.string(val)
}

// MessagingSourceTemporary returns an attribute KeyValue conforming to the
// "messaging.source.temporary" semantic conventions. It represents a boolean
// that is true if the message source is temporary and might not exist anymore
// after messages are processed.
export function messaging_source_temporary(val: boolean) -> attribute::KeyValue {
    return MESSAGING_SOURCE_TEMPORARY_KEY.bool(val)
}

// MessagingSourceAnonymous returns an attribute KeyValue conforming to the
// "messaging.source.anonymous" semantic conventions. It represents a boolean
// that is true if the message source is anonymous (could be unnamed or have
// auto-generated name).
export function messaging_source_anonymous(val: boolean) -> attribute::KeyValue {
    return MESSAGING_SOURCE_ANONYMOUS_KEY.bool(val)
}

// General attributes used in messaging systems.
// MessagingSystemKey is the attribute Key conforming to the
// "messaging.system" semantic conventions. It represents a string
// identifying the messaging system.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'kafka', 'rabbitmq', 'rocketmq', 'activemq', 'AmazonSQS'
export const MESSAGING_SYSTEM_KEY = ("messaging.system" as attribute::Key)
// MessagingOperationKey is the attribute Key conforming to the
// "messaging.operation" semantic conventions. It represents a string
// identifying the kind of messaging operation as defined in the [Operation
// names](#operation-names) section above.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
// Note: If a custom value is used, it MUST be of low cardinality.
export const MESSAGING_OPERATION_KEY = ("messaging.operation" as attribute::Key)
// MessagingBatchMessageCountKey is the attribute Key conforming to the
// "messaging.batch.message_count" semantic conventions. It represents the
// number of messages sent, received, or processed in the scope of the
// batching operation.
//
// Type: int
// RequirementLevel: ConditionallyRequired (If the span describes an
// operation on a batch of messages.)
// Stability: stable
// Examples: 0, 1, 2
// Note: Instrumentations SHOULD NOT set `messaging.batch.message_count` on
// spans that operate with a single message. When a messaging client
// library supports both batch and single-message API for the same
// operation, instrumentations SHOULD use `messaging.batch.message_count`
// for batching APIs and SHOULD NOT use it for single-message APIs.
export const MESSAGING_BATCH_MESSAGE_COUNT_KEY = ("messaging.batch.message_count" as attribute::Key)

// publish
export let messaging_operation_publish = MESSAGING_OPERATION_KEY.string("publish")
// receive
export let messaging_operation_receive = MESSAGING_OPERATION_KEY.string("receive")
// process
export let messaging_operation_process = MESSAGING_OPERATION_KEY.string("process")

// MessagingSystem returns an attribute KeyValue conforming to the
// "messaging.system" semantic conventions. It represents a string identifying
// the messaging system.
export function messaging_system(val: string) -> attribute::KeyValue {
    return MESSAGING_SYSTEM_KEY.string(val)
}

// MessagingBatchMessageCount returns an attribute KeyValue conforming to
// the "messaging.batch.message_count" semantic conventions. It represents the
// number of messages sent, received, or processed in the scope of the batching
// operation.
export function messaging_batch_message_count(val: integer) -> attribute::KeyValue {
    return MESSAGING_BATCH_MESSAGE_COUNT_KEY.int(val)
}

// Semantic convention for a consumer of messages received from a messaging
// system
// MessagingConsumerIDKey is the attribute Key conforming to the
// "messaging.consumer.id" semantic conventions. It represents the
// identifier for the consumer receiving a message. For Kafka, set it to
// `{messaging.kafka.consumer.group} - {messaging.kafka.client_id}`, if
// both are present, or only `messaging.kafka.consumer.group`. For brokers,
// such as RabbitMQ and Artemis, set it to the `client_id` of the client
// consuming the message.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'mygroup - client-6'
export const MESSAGING_CONSUMER_ID_KEY = ("messaging.consumer.id" as attribute::Key)

// MessagingConsumerID returns an attribute KeyValue conforming to the
// "messaging.consumer.id" semantic conventions. It represents the identifier
// for the consumer receiving a message. For Kafka, set it to
// `{messaging.kafka.consumer.group} - {messaging.kafka.client_id}`, if both
// are present, or only `messaging.kafka.consumer.group`. For brokers, such as
// RabbitMQ and Artemis, set it to the `client_id` of the client consuming the
// message.
export function messaging_consumer_id(val: string) -> attribute::KeyValue {
    return MESSAGING_CONSUMER_ID_KEY.string(val)
}

// Attributes for RabbitMQ
// MessagingRabbitmqDestinationRoutingKeyKey is the attribute Key
// conforming to the "messaging.rabbitmq.destination.routing_key" semantic
// conventions. It represents the rabbitMQ message routing key.
//
// Type: string
// RequirementLevel: ConditionallyRequired (If not empty.)
// Stability: stable
// Examples: 'myKey'
export const MESSAGING_RABBITMQ_DESTINATION_ROUTING_KEY_KEY = ("messaging.rabbitmq.destination.routing_key" as attribute::Key)

// MessagingRabbitmqDestinationRoutingKey returns an attribute KeyValue
// conforming to the "messaging.rabbitmq.destination.routing_key" semantic
// conventions. It represents the rabbitMQ message routing key.
export function messaging_rabbitmq_destination_routing_key(val: string) -> attribute::KeyValue {
    return MESSAGING_RABBITMQ_DESTINATION_ROUTING_KEY_KEY.string(val)
}

// Attributes for Apache Kafka
// MessagingKafkaMessageKeyKey is the attribute Key conforming to the
// "messaging.kafka.message.key" semantic conventions. It represents the
// message keys in Kafka are used for grouping alike messages to ensure
// they're processed on the same partition. They differ from
// `messaging.message.id` in that they're not unique. If the key is `null`,
// the attribute MUST NOT be set.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'myKey'
// Note: If the key type is not string, it's string representation has to
// be supplied for the attribute. If the key has no unambiguous, canonical
// string form, don't include its value.
export const MESSAGING_KAFKA_MESSAGE_KEY_KEY = ("messaging.kafka.message.key" as attribute::Key)
// MessagingKafkaConsumerGroupKey is the attribute Key conforming to the
// "messaging.kafka.consumer.group" semantic conventions. It represents the
// name of the Kafka Consumer Group that is handling the message. Only
// applies to consumers, not producers.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'my-group'
export const MESSAGING_KAFKA_CONSUMER_GROUP_KEY = ("messaging.kafka.consumer.group" as attribute::Key)
// MessagingKafkaClientIDKey is the attribute Key conforming to the
// "messaging.kafka.client_id" semantic conventions. It represents the
// client ID for the Consumer or Producer that is handling the message.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'client-5'
export const MESSAGING_KAFKA_CLIENT_ID_KEY = ("messaging.kafka.client_id" as attribute::Key)
// MessagingKafkaDestinationPartitionKey is the attribute Key conforming to
// the "messaging.kafka.destination.partition" semantic conventions. It
// represents the partition the message is sent to.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 2
export const MESSAGING_KAFKA_DESTINATION_PARTITION_KEY = ("messaging.kafka.destination.partition" as attribute::Key)
// MessagingKafkaSourcePartitionKey is the attribute Key conforming to the
// "messaging.kafka.source.partition" semantic conventions. It represents
// the partition the message is received from.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 2
export const MESSAGING_KAFKA_SOURCE_PARTITION_KEY = ("messaging.kafka.source.partition" as attribute::Key)
// MessagingKafkaMessageOffsetKey is the attribute Key conforming to the
// "messaging.kafka.message.offset" semantic conventions. It represents the
// offset of a record in the corresponding Kafka partition.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 42
export const MESSAGING_KAFKA_MESSAGE_OFFSET_KEY = ("messaging.kafka.message.offset" as attribute::Key)
// MessagingKafkaMessageTombstoneKey is the attribute Key conforming to the
// "messaging.kafka.message.tombstone" semantic conventions. It represents
// a boolean that is true if the message is a tombstone.
//
// Type: boolean
// RequirementLevel: ConditionallyRequired (If value is `true`. When
// missing, the value is assumed to be `false`.)
// Stability: stable
export const MESSAGING_KAFKA_MESSAGE_TOMBSTONE_KEY = ("messaging.kafka.message.tombstone" as attribute::Key)

// MessagingKafkaMessageKey returns an attribute KeyValue conforming to the
// "messaging.kafka.message.key" semantic conventions. It represents the
// message keys in Kafka are used for grouping alike messages to ensure they're
// processed on the same partition. They differ from `messaging.message.id` in
// that they're not unique. If the key is `null`, the attribute MUST NOT be
// set.
export function messaging_kafka_message_key(val: string) -> attribute::KeyValue {
    return MESSAGING_KAFKA_MESSAGE_KEY_KEY.string(val)
}

// MessagingKafkaConsumerGroup returns an attribute KeyValue conforming to
// the "messaging.kafka.consumer.group" semantic conventions. It represents the
// name of the Kafka Consumer Group that is handling the message. Only applies
// to consumers, not producers.
export function messaging_kafka_consumer_group(val: string) -> attribute::KeyValue {
    return MESSAGING_KAFKA_CONSUMER_GROUP_KEY.string(val)
}

// MessagingKafkaClientID returns an attribute KeyValue conforming to the
// "messaging.kafka.client_id" semantic conventions. It represents the client
// ID for the Consumer or Producer that is handling the message.
export function messaging_kafka_client_id(val: string) -> attribute::KeyValue {
    return MESSAGING_KAFKA_CLIENT_ID_KEY.string(val)
}

// MessagingKafkaDestinationPartition returns an attribute KeyValue
// conforming to the "messaging.kafka.destination.partition" semantic
// conventions. It represents the partition the message is sent to.
export function messaging_kafka_destination_partition(val: integer) -> attribute::KeyValue {
    return MESSAGING_KAFKA_DESTINATION_PARTITION_KEY.int(val)
}

// MessagingKafkaSourcePartition returns an attribute KeyValue conforming to
// the "messaging.kafka.source.partition" semantic conventions. It represents
// the partition the message is received from.
export function messaging_kafka_source_partition(val: integer) -> attribute::KeyValue {
    return MESSAGING_KAFKA_SOURCE_PARTITION_KEY.int(val)
}

// MessagingKafkaMessageOffset returns an attribute KeyValue conforming to
// the "messaging.kafka.message.offset" semantic conventions. It represents the
// offset of a record in the corresponding Kafka partition.
export function messaging_kafka_message_offset(val: integer) -> attribute::KeyValue {
    return MESSAGING_KAFKA_MESSAGE_OFFSET_KEY.int(val)
}

// MessagingKafkaMessageTombstone returns an attribute KeyValue conforming
// to the "messaging.kafka.message.tombstone" semantic conventions. It
// represents a boolean that is true if the message is a tombstone.
export function messaging_kafka_message_tombstone(val: boolean) -> attribute::KeyValue {
    return MESSAGING_KAFKA_MESSAGE_TOMBSTONE_KEY.bool(val)
}

// Attributes for Apache RocketMQ
// MessagingRocketmqNamespaceKey is the attribute Key conforming to the
// "messaging.rocketmq.namespace" semantic conventions. It represents the
// namespace of RocketMQ resources, resources in different namespaces are
// individual.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'myNamespace'
export const MESSAGING_ROCKETMQ_NAMESPACE_KEY = ("messaging.rocketmq.namespace" as attribute::Key)
// MessagingRocketmqClientGroupKey is the attribute Key conforming to the
// "messaging.rocketmq.client_group" semantic conventions. It represents
// the name of the RocketMQ producer/consumer group that is handling the
// message. The client type is identified by the SpanKind.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'myConsumerGroup'
export const MESSAGING_ROCKETMQ_CLIENT_GROUP_KEY = ("messaging.rocketmq.client_group" as attribute::Key)
// MessagingRocketmqClientIDKey is the attribute Key conforming to the
// "messaging.rocketmq.client_id" semantic conventions. It represents the
// unique identifier for each client.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'myhost@8742@s8083jm'
export const MESSAGING_ROCKETMQ_CLIENT_ID_KEY = ("messaging.rocketmq.client_id" as attribute::Key)
// MessagingRocketmqMessageDeliveryTimestampKey is the attribute Key
// conforming to the "messaging.rocketmq.message.delivery_timestamp"
// semantic conventions. It represents the timestamp in milliseconds that
// the delay message is expected to be delivered to consumer.
//
// Type: int
// RequirementLevel: ConditionallyRequired (If the message type is delay
// and delay time level is not specified.)
// Stability: stable
// Examples: 1665987217045
export const MESSAGING_ROCKETMQ_MESSAGE_DELIVERY_TIMESTAMP_KEY = ("messaging.rocketmq.message.delivery_timestamp" as attribute::Key)
// MessagingRocketmqMessageDelayTimeLevelKey is the attribute Key
// conforming to the "messaging.rocketmq.message.delay_time_level" semantic
// conventions. It represents the delay time level for delay message, which
// determines the message delay time.
//
// Type: int
// RequirementLevel: ConditionallyRequired (If the message type is delay
// and delivery timestamp is not specified.)
// Stability: stable
// Examples: 3
export const MESSAGING_ROCKETMQ_MESSAGE_DELAY_TIME_LEVEL_KEY = ("messaging.rocketmq.message.delay_time_level" as attribute::Key)
// MessagingRocketmqMessageGroupKey is the attribute Key conforming to the
// "messaging.rocketmq.message.group" semantic conventions. It represents
// the it is essential for FIFO message. Messages that belong to the same
// message group are always processed one by one within the same consumer
// group.
//
// Type: string
// RequirementLevel: ConditionallyRequired (If the message type is FIFO.)
// Stability: stable
// Examples: 'myMessageGroup'
export const MESSAGING_ROCKETMQ_MESSAGE_GROUP_KEY = ("messaging.rocketmq.message.group" as attribute::Key)
// MessagingRocketmqMessageTypeKey is the attribute Key conforming to the
// "messaging.rocketmq.message.type" semantic conventions. It represents
// the type of message.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_ROCKETMQ_MESSAGE_TYPE_KEY = ("messaging.rocketmq.message.type" as attribute::Key)
// MessagingRocketmqMessageTagKey is the attribute Key conforming to the
// "messaging.rocketmq.message.tag" semantic conventions. It represents the
// secondary classifier of message besides topic.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'tagA'
export const MESSAGING_ROCKETMQ_MESSAGE_TAG_KEY = ("messaging.rocketmq.message.tag" as attribute::Key)
// MessagingRocketmqMessageKeysKey is the attribute Key conforming to the
// "messaging.rocketmq.message.keys" semantic conventions. It represents
// the key(s) of message, another way to mark message besides message id.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: 'keyA', 'keyB'
export const MESSAGING_ROCKETMQ_MESSAGE_KEYS_KEY = ("messaging.rocketmq.message.keys" as attribute::Key)
// MessagingRocketmqConsumptionModelKey is the attribute Key conforming to
// the "messaging.rocketmq.consumption_model" semantic conventions. It
// represents the model of message consumption. This only applies to
// consumer spans.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const MESSAGING_ROCKETMQ_CONSUMPTION_MODEL_KEY = ("messaging.rocketmq.consumption_model" as attribute::Key)

// Normal message
export let messaging_rocketmq_message_type_normal = MESSAGING_ROCKETMQ_MESSAGE_TYPE_KEY.string("normal")
// FIFO message
export let messaging_rocketmq_message_type_fifo = MESSAGING_ROCKETMQ_MESSAGE_TYPE_KEY.string("fifo")
// Delay message
export let messaging_rocketmq_message_type_delay = MESSAGING_ROCKETMQ_MESSAGE_TYPE_KEY.string("delay")
// Transaction message
export let messaging_rocketmq_message_type_transaction = MESSAGING_ROCKETMQ_MESSAGE_TYPE_KEY.string("transaction")

// Clustering consumption model
export let messaging_rocketmq_consumption_model_clustering = MESSAGING_ROCKETMQ_CONSUMPTION_MODEL_KEY.string("clustering")
// Broadcasting consumption model
export let messaging_rocketmq_consumption_model_broadcasting = MESSAGING_ROCKETMQ_CONSUMPTION_MODEL_KEY.string("broadcasting")

// MessagingRocketmqNamespace returns an attribute KeyValue conforming to
// the "messaging.rocketmq.namespace" semantic conventions. It represents the
// namespace of RocketMQ resources, resources in different namespaces are
// individual.
export function messaging_rocketmq_namespace(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_NAMESPACE_KEY.string(val)
}

// MessagingRocketmqClientGroup returns an attribute KeyValue conforming to
// the "messaging.rocketmq.client_group" semantic conventions. It represents
// the name of the RocketMQ producer/consumer group that is handling the
// message. The client type is identified by the SpanKind.
export function messaging_rocketmq_client_group(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_CLIENT_GROUP_KEY.string(val)
}

// MessagingRocketmqClientID returns an attribute KeyValue conforming to the
// "messaging.rocketmq.client_id" semantic conventions. It represents the
// unique identifier for each client.
export function messaging_rocketmq_client_id(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_CLIENT_ID_KEY.string(val)
}

// MessagingRocketmqMessageDeliveryTimestamp returns an attribute KeyValue
// conforming to the "messaging.rocketmq.message.delivery_timestamp" semantic
// conventions. It represents the timestamp in milliseconds that the delay
// message is expected to be delivered to consumer.
export function messaging_rocketmq_message_delivery_timestamp(val: integer) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_MESSAGE_DELIVERY_TIMESTAMP_KEY.int(val)
}

// MessagingRocketmqMessageDelayTimeLevel returns an attribute KeyValue
// conforming to the "messaging.rocketmq.message.delay_time_level" semantic
// conventions. It represents the delay time level for delay message, which
// determines the message delay time.
export function messaging_rocketmq_message_delay_time_level(val: integer) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_MESSAGE_DELAY_TIME_LEVEL_KEY.int(val)
}

// MessagingRocketmqMessageGroup returns an attribute KeyValue conforming to
// the "messaging.rocketmq.message.group" semantic conventions. It represents
// the it is essential for FIFO message. Messages that belong to the same
// message group are always processed one by one within the same consumer
// group.
export function messaging_rocketmq_message_group(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_MESSAGE_GROUP_KEY.string(val)
}

// MessagingRocketmqMessageTag returns an attribute KeyValue conforming to
// the "messaging.rocketmq.message.tag" semantic conventions. It represents the
// secondary classifier of message besides topic.
export function messaging_rocketmq_message_tag(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_MESSAGE_TAG_KEY.string(val)
}

// MessagingRocketmqMessageKeys returns an attribute KeyValue conforming to
// the "messaging.rocketmq.message.keys" semantic conventions. It represents
// the key(s) of message, another way to mark message besides message id.
export function messaging_rocketmq_message_keys(val: [string]...) -> attribute::KeyValue {
    return MESSAGING_ROCKETMQ_MESSAGE_KEYS_KEY.string_slice(val)
}

// Semantic conventions for remote procedure calls.
// RPCSystemKey is the attribute Key conforming to the "rpc.system"
// semantic conventions. It represents a string identifying the remoting
// system. See below for a list of well-known identifiers.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
export const RPC_SYSTEM_KEY = ("rpc.system" as attribute::Key)
// RPCServiceKey is the attribute Key conforming to the "rpc.service"
// semantic conventions. It represents the full (logical) name of the
// service being called, including its package name, if applicable.
//
// Type: string
// RequirementLevel: Recommended
// Stability: stable
// Examples: 'myservice.EchoService'
// Note: This is the logical name of the service from the RPC interface
// perspective, which can be different from the name of any implementing
// class. The `code.namespace` attribute may be used to store the latter
// (despite the attribute name, it may include a class name; e.g., class
// with method actually executing the call on the server side, RPC client
// stub class on the client side).
export const RPC_SERVICE_KEY = ("rpc.service" as attribute::Key)
// RPCMethodKey is the attribute Key conforming to the "rpc.method"
// semantic conventions. It represents the name of the (logical) method
// being called, must be equal to the $method part in the span name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: stable
// Examples: 'exampleMethod'
// Note: This is the logical name of the method from the RPC interface
// perspective, which can be different from the name of any implementing
// method/function. The `code.function` attribute may be used to store the
// latter (e.g., method actually executing the call on the server side, RPC
// client stub method on the client side).
export const RPC_METHOD_KEY = ("rpc.method" as attribute::Key)

// gRPC
export let rpc_system_grpc = RPC_SYSTEM_KEY.string("grpc")
// Java RMI
export let rpc_system_java_rmi = RPC_SYSTEM_KEY.string("java_rmi")
// .NET WCF
export let rpc_system_dotnet_wcf = RPC_SYSTEM_KEY.string("dotnet_wcf")
// Apache Dubbo
export let rpc_system_apache_dubbo = RPC_SYSTEM_KEY.string("apache_dubbo")

// RPCService returns an attribute KeyValue conforming to the "rpc.service"
// semantic conventions. It represents the full (logical) name of the service
// being called, including its package name, if applicable.
export function rpc_service(val: string) -> attribute::KeyValue {
    return RPC_SERVICE_KEY.string(val)
}

// RPCMethod returns an attribute KeyValue conforming to the "rpc.method"
// semantic conventions. It represents the name of the (logical) method being
// called, must be equal to the $method part in the span name.
export function rpc_method(val: string) -> attribute::KeyValue {
    return RPC_METHOD_KEY.string(val)
}

// Tech-specific attributes for gRPC.
// RPCGRPCStatusCodeKey is the attribute Key conforming to the
// "rpc.grpc.status_code" semantic conventions. It represents the [numeric
// status
// code](https://github.com/grpc/grpc/blob/v1.33.2/doc/statuscodes.md) of
// the gRPC request.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
export const RPCGRPC_STATUS_CODE_KEY = ("rpc.grpc.status_code" as attribute::Key)

// OK
export let rpcgrpc_status_code_ok = RPCGRPC_STATUS_CODE_KEY.int(0)
// CANCELLED
export let rpcgrpc_status_code_cancelled = RPCGRPC_STATUS_CODE_KEY.int(1)
// UNKNOWN
export let rpcgrpc_status_code_unknown = RPCGRPC_STATUS_CODE_KEY.int(2)
// INVALID_ARGUMENT
export let rpcgrpc_status_code_invalid_argument = RPCGRPC_STATUS_CODE_KEY.int(3)
// DEADLINE_EXCEEDED
export let rpcgrpc_status_code_deadline_exceeded = RPCGRPC_STATUS_CODE_KEY.int(4)
// NOT_FOUND
export let rpcgrpc_status_code_not_found = RPCGRPC_STATUS_CODE_KEY.int(5)
// ALREADY_EXISTS
export let rpcgrpc_status_code_already_exists = RPCGRPC_STATUS_CODE_KEY.int(6)
// PERMISSION_DENIED
export let rpcgrpc_status_code_permission_denied = RPCGRPC_STATUS_CODE_KEY.int(7)
// RESOURCE_EXHAUSTED
export let rpcgrpc_status_code_resource_exhausted = RPCGRPC_STATUS_CODE_KEY.int(8)
// FAILED_PRECONDITION
export let rpcgrpc_status_code_failed_precondition = RPCGRPC_STATUS_CODE_KEY.int(9)
// ABORTED
export let rpcgrpc_status_code_aborted = RPCGRPC_STATUS_CODE_KEY.int(10)
// OUT_OF_RANGE
export let rpcgrpc_status_code_out_of_range = RPCGRPC_STATUS_CODE_KEY.int(11)
// UNIMPLEMENTED
export let rpcgrpc_status_code_unimplemented = RPCGRPC_STATUS_CODE_KEY.int(12)
// INTERNAL
export let rpcgrpc_status_code_internal = RPCGRPC_STATUS_CODE_KEY.int(13)
// UNAVAILABLE
export let rpcgrpc_status_code_unavailable = RPCGRPC_STATUS_CODE_KEY.int(14)
// DATA_LOSS
export let rpcgrpc_status_code_data_loss = RPCGRPC_STATUS_CODE_KEY.int(15)
// UNAUTHENTICATED
export let rpcgrpc_status_code_unauthenticated = RPCGRPC_STATUS_CODE_KEY.int(16)

// Tech-specific attributes for [JSON RPC](https://www.jsonrpc.org/).
// RPCJsonrpcVersionKey is the attribute Key conforming to the
// "rpc.jsonrpc.version" semantic conventions. It represents the protocol
// version as in `jsonrpc` property of request/response. Since JSON-RPC 1.0
// does not specify this, the value can be omitted.
//
// Type: string
// RequirementLevel: ConditionallyRequired (If other than the default
// version (`1.0`))
// Stability: stable
// Examples: '2.0', '1.0'
export const RPC_JSONRPC_VERSION_KEY = ("rpc.jsonrpc.version" as attribute::Key)
// RPCJsonrpcRequestIDKey is the attribute Key conforming to the
// "rpc.jsonrpc.request_id" semantic conventions. It represents the `id`
// property of request or response. Since protocol allows id to be int,
// string, `null` or missing (for notifications), value is expected to be
// cast to string for simplicity. Use empty string in case of `null` value.
// Omit entirely if this is a notification.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '10', 'request-7', ''
export const RPC_JSONRPC_REQUEST_ID_KEY = ("rpc.jsonrpc.request_id" as attribute::Key)
// RPCJsonrpcErrorCodeKey is the attribute Key conforming to the
// "rpc.jsonrpc.error_code" semantic conventions. It represents the
// `error.code` property of response if it is an error response.
//
// Type: int
// RequirementLevel: ConditionallyRequired (If response is not successful.)
// Stability: stable
// Examples: -32700, 100
export const RPC_JSONRPC_ERROR_CODE_KEY = ("rpc.jsonrpc.error_code" as attribute::Key)
// RPCJsonrpcErrorMessageKey is the attribute Key conforming to the
// "rpc.jsonrpc.error_message" semantic conventions. It represents the
// `error.message` property of response if it is an error response.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Parse error', 'User already exists'
export const RPC_JSONRPC_ERROR_MESSAGE_KEY = ("rpc.jsonrpc.error_message" as attribute::Key)

// RPCJsonrpcVersion returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.version" semantic conventions. It represents the protocol
// version as in `jsonrpc` property of request/response. Since JSON-RPC 1.0
// does not specify this, the value can be omitted.
export function rpc_jsonrpc_version(val: string) -> attribute::KeyValue {
    return RPC_JSONRPC_VERSION_KEY.string(val)
}

// RPCJsonrpcRequestID returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.request_id" semantic conventions. It represents the `id`
// property of request or response. Since protocol allows id to be int, string,
// `null` or missing (for notifications), value is expected to be cast to
// string for simplicity. Use empty string in case of `null` value. Omit
// entirely if this is a notification.
export function rpc_jsonrpc_request_id(val: string) -> attribute::KeyValue {
    return RPC_JSONRPC_REQUEST_ID_KEY.string(val)
}

// RPCJsonrpcErrorCode returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.error_code" semantic conventions. It represents the
// `error.code` property of response if it is an error response.
export function rpc_jsonrpc_error_code(val: integer) -> attribute::KeyValue {
    return RPC_JSONRPC_ERROR_CODE_KEY.int(val)
}

// RPCJsonrpcErrorMessage returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.error_message" semantic conventions. It represents the
// `error.message` property of response if it is an error response.
export function rpc_jsonrpc_error_message(val: string) -> attribute::KeyValue {
    return RPC_JSONRPC_ERROR_MESSAGE_KEY.string(val)
}
