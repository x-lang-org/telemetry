// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

// Code generated from semantic convention specification. DO NOT EDIT.

module semconv

import "go.opentelemetry.io/otel/attribute"

// Namespace: android
// AndroidAppStateKey is the attribute Key conforming to the "android.app.state"
// semantic conventions. It represents the this attribute represents the state
// of the application.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "created"
// Note: The Android lifecycle states are defined in
// [Activity lifecycle callbacks], and from which the `OS identifiers` are
// derived.
//
// [Activity lifecycle callbacks]: https://developer.android.com/guide/components/activities/activity-lifecycle#lc
export const ANDROID_APP_STATE_KEY = ("android.app.state" as attribute::Key)
// AndroidOSAPILevelKey is the attribute Key conforming to the
// "android.os.api_level" semantic conventions. It represents the uniquely
// identifies the framework API revision offered by a version (`os.version`) of
// the android operating system. More information can be found in the
// [Android API levels documentation].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "33", "32"
//
// [Android API levels documentation]: https://developer.android.com/guide/topics/manifest/uses-sdk-element#ApiLevels
export const ANDROID_OSAPI_LEVEL_KEY = ("android.os.api_level" as attribute::Key)

// AndroidOSAPILevel returns an attribute KeyValue conforming to the
// "android.os.api_level" semantic conventions. It represents the uniquely
// identifies the framework API revision offered by a version (`os.version`) of
// the android operating system. More information can be found in the
// [Android API levels documentation].
//
// [Android API levels documentation]: https://developer.android.com/guide/topics/manifest/uses-sdk-element#ApiLevels
export function android_osapi_level(val: string) -> attribute::KeyValue {
    return ANDROID_OSAPI_LEVEL_KEY.string(val)
}

// Enum values for android.app.state
// Any time before Activity.onResume() or, if the app has no Activity,
// Context.startService() has been called in the app for the first time.
//
// Stability: development
export let android_app_state_created = ANDROID_APP_STATE_KEY.string("created")
// Any time after Activity.onPause() or, if the app has no Activity,
// Context.stopService() has been called when the app was in the foreground
// state.
//
// Stability: development
export let android_app_state_background = ANDROID_APP_STATE_KEY.string("background")
// Any time after Activity.onResume() or, if the app has no Activity,
// Context.startService() has been called when the app was in either the created
// or background states.
//
// Stability: development
export let android_app_state_foreground = ANDROID_APP_STATE_KEY.string("foreground")

// Namespace: app
// AppBuildIDKey is the attribute Key conforming to the "app.build_id" semantic
// conventions. It represents the unique identifier for a particular build or
// compilation of the application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "6cff0a7e-cefc-4668-96f5-1273d8b334d0",
// "9f2b833506aa6973a92fde9733e6271f", "my-app-1.0.0-code-123"
export const APP_BUILD_ID_KEY = ("app.build_id" as attribute::Key)
// AppInstallationIDKey is the attribute Key conforming to the
// "app.installation.id" semantic conventions. It represents a unique identifier
// representing the installation of an application on a specific device.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2ab2916d-a51f-4ac8-80ee-45ac31a28092"
// Note: Its value SHOULD persist across launches of the same application
// installation, including through application upgrades.
// It SHOULD change if the application is uninstalled or if all applications of
// the vendor are uninstalled.
// Additionally, users might be able to reset this value (e.g. by clearing
// application data).
// If an app is installed multiple times on the same device (e.g. in different
// accounts on Android), each `app.installation.id` SHOULD have a different
// value.
// If multiple OpenTelemetry SDKs are used within the same application, they
// SHOULD use the same value for `app.installation.id`.
// Hardware IDs (e.g. serial number, IMEI, MAC address) MUST NOT be used as the
// `app.installation.id`.
//
// For iOS, this value SHOULD be equal to the [vendor identifier].
//
// For Android, examples of `app.installation.id` implementations include:
//
//   - [Firebase Installation ID].
//   - A globally unique UUID which is persisted across sessions in your
//     application.
//   - [App set ID].
//   - [`Settings.getString(Settings.Secure.ANDROID_ID)`].
//
// More information about Android identifier best practices can be found in the
// [Android user data IDs guide].
//
// [vendor identifier]: https://developer.apple.com/documentation/uikit/uidevice/identifierforvendor
// [Firebase Installation ID]: https://firebase.google.com/docs/projects/manage-installations
// [App set ID]: https://developer.android.com/identity/app-set-id
// [`Settings.getString(Settings.Secure.ANDROID_ID)`]: https://developer.android.com/reference/android/provider/Settings.Secure#ANDROID_ID
// [Android user data IDs guide]: https://developer.android.com/training/articles/user-data-ids
export const APP_INSTALLATION_ID_KEY = ("app.installation.id" as attribute::Key)
// AppJankFrameCountKey is the attribute Key conforming to the
// "app.jank.frame_count" semantic conventions. It represents a number of frame
// renders that experienced jank.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 9, 42
// Note: Depending on platform limitations, the value provided MAY be
// approximation.
export const APP_JANK_FRAME_COUNT_KEY = ("app.jank.frame_count" as attribute::Key)
// AppJankPeriodKey is the attribute Key conforming to the "app.jank.period"
// semantic conventions. It represents the time period, in seconds, for which
// this jank is being reported.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0, 5.0, 10.24
export const APP_JANK_PERIOD_KEY = ("app.jank.period" as attribute::Key)
// AppJankThresholdKey is the attribute Key conforming to the
// "app.jank.threshold" semantic conventions. It represents the minimum
// rendering threshold for this jank, in seconds.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0.016, 0.7, 1.024
export const APP_JANK_THRESHOLD_KEY = ("app.jank.threshold" as attribute::Key)
// AppScreenCoordinateXKey is the attribute Key conforming to the
// "app.screen.coordinate.x" semantic conventions. It represents the x
// (horizontal) coordinate of a screen coordinate, in screen pixels.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0, 131
export const APP_SCREEN_COORDINATE_X_KEY = ("app.screen.coordinate.x" as attribute::Key)
// AppScreenCoordinateYKey is the attribute Key conforming to the
// "app.screen.coordinate.y" semantic conventions. It represents the y
// (vertical) component of a screen coordinate, in screen pixels.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 12, 99
export const APP_SCREEN_COORDINATE_Y_KEY = ("app.screen.coordinate.y" as attribute::Key)
// AppWidgetIDKey is the attribute Key conforming to the "app.widget.id"
// semantic conventions. It represents an identifier that uniquely
// differentiates this widget from other widgets in the same application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "f9bc787d-ff05-48ad-90e1-fca1d46130b3", "submit_order_1829"
// Note: A widget is an application component, typically an on-screen visual GUI
// element.
export const APP_WIDGET_ID_KEY = ("app.widget.id" as attribute::Key)
// AppWidgetNameKey is the attribute Key conforming to the "app.widget.name"
// semantic conventions. It represents the name of an application widget.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "submit", "attack", "Clear Cart"
// Note: A widget is an application component, typically an on-screen visual GUI
// element.
export const APP_WIDGET_NAME_KEY = ("app.widget.name" as attribute::Key)

// AppBuildID returns an attribute KeyValue conforming to the "app.build_id"
// semantic conventions. It represents the unique identifier for a particular
// build or compilation of the application.
export function app_build_id(val: string) -> attribute::KeyValue {
    return APP_BUILD_ID_KEY.string(val)
}

// AppInstallationID returns an attribute KeyValue conforming to the
// "app.installation.id" semantic conventions. It represents a unique identifier
// representing the installation of an application on a specific device.
export function app_installation_id(val: string) -> attribute::KeyValue {
    return APP_INSTALLATION_ID_KEY.string(val)
}

// AppJankFrameCount returns an attribute KeyValue conforming to the
// "app.jank.frame_count" semantic conventions. It represents a number of frame
// renders that experienced jank.
export function app_jank_frame_count(val: integer) -> attribute::KeyValue {
    return APP_JANK_FRAME_COUNT_KEY.int(val)
}

// AppJankPeriod returns an attribute KeyValue conforming to the
// "app.jank.period" semantic conventions. It represents the time period, in
// seconds, for which this jank is being reported.
export function app_jank_period(val: float) -> attribute::KeyValue {
    return APP_JANK_PERIOD_KEY.float64(val)
}

// AppJankThreshold returns an attribute KeyValue conforming to the
// "app.jank.threshold" semantic conventions. It represents the minimum rendering
// threshold for this jank, in seconds.
export function app_jank_threshold(val: float) -> attribute::KeyValue {
    return APP_JANK_THRESHOLD_KEY.float64(val)
}

// AppScreenCoordinateX returns an attribute KeyValue conforming to the
// "app.screen.coordinate.x" semantic conventions. It represents the x
// (horizontal) coordinate of a screen coordinate, in screen pixels.
export function app_screen_coordinate_x(val: integer) -> attribute::KeyValue {
    return APP_SCREEN_COORDINATE_X_KEY.int(val)
}

// AppScreenCoordinateY returns an attribute KeyValue conforming to the
// "app.screen.coordinate.y" semantic conventions. It represents the y (vertical)
// component of a screen coordinate, in screen pixels.
export function app_screen_coordinate_y(val: integer) -> attribute::KeyValue {
    return APP_SCREEN_COORDINATE_Y_KEY.int(val)
}

// AppWidgetID returns an attribute KeyValue conforming to the "app.widget.id"
// semantic conventions. It represents an identifier that uniquely differentiates
// this widget from other widgets in the same application.
export function app_widget_id(val: string) -> attribute::KeyValue {
    return APP_WIDGET_ID_KEY.string(val)
}

// AppWidgetName returns an attribute KeyValue conforming to the
// "app.widget.name" semantic conventions. It represents the name of an
// application widget.
export function app_widget_name(val: string) -> attribute::KeyValue {
    return APP_WIDGET_NAME_KEY.string(val)
}

// Namespace: artifact
// ArtifactAttestationFilenameKey is the attribute Key conforming to the
// "artifact.attestation.filename" semantic conventions. It represents the
// provenance filename of the built attestation which directly relates to the
// build artifact filename. This filename SHOULD accompany the artifact at
// publish time. See the [SLSA Relationship] specification for more information.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "golang-binary-amd64-v0.1.0.attestation",
// "docker-image-amd64-v0.1.0.intoto.json1", "release-1.tar.gz.attestation",
// "file-name-package.tar.gz.intoto.json1"
//
// [SLSA Relationship]: https://slsa.dev/spec/v1.0/distributing-provenance#relationship-between-artifacts-and-attestations
export const ARTIFACT_ATTESTATION_FILENAME_KEY = ("artifact.attestation.filename" as attribute::Key)
// ArtifactAttestationHashKey is the attribute Key conforming to the
// "artifact.attestation.hash" semantic conventions. It represents the full
// [hash value (see glossary)], of the built attestation. Some envelopes in the
// [software attestation space] also refer to this as the **digest**.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1b31dfcd5b7f9267bf2ff47651df1cfb9147b9e4df1f335accf65b4cda498408"
//
// [hash value (see glossary)]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf
// [software attestation space]: https://github.com/in-toto/attestation/tree/main/spec
export const ARTIFACT_ATTESTATION_HASH_KEY = ("artifact.attestation.hash" as attribute::Key)
// ArtifactAttestationIDKey is the attribute Key conforming to the
// "artifact.attestation.id" semantic conventions. It represents the id of the
// build [software attestation].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "123"
//
// [software attestation]: https://slsa.dev/attestation-model
export const ARTIFACT_ATTESTATION_ID_KEY = ("artifact.attestation.id" as attribute::Key)
// ArtifactFilenameKey is the attribute Key conforming to the
// "artifact.filename" semantic conventions. It represents the human readable
// file name of the artifact, typically generated during build and release
// processes. Often includes the package name and version in the file name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "golang-binary-amd64-v0.1.0", "docker-image-amd64-v0.1.0",
// "release-1.tar.gz", "file-name-package.tar.gz"
// Note: This file name can also act as the [Package Name]
// in cases where the package ecosystem maps accordingly.
// Additionally, the artifact [can be published]
// for others, but that is not a guarantee.
//
// [Package Name]: https://slsa.dev/spec/v1.0/terminology#package-model
// [can be published]: https://slsa.dev/spec/v1.0/terminology#software-supply-chain
export const ARTIFACT_FILENAME_KEY = ("artifact.filename" as attribute::Key)
// ArtifactHashKey is the attribute Key conforming to the "artifact.hash"
// semantic conventions. It represents the full [hash value (see glossary)],
// often found in checksum.txt on a release of the artifact and used to verify
// package integrity.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "9ff4c52759e2c4ac70b7d517bc7fcdc1cda631ca0045271ddd1b192544f8a3e9"
// Note: The specific algorithm used to create the cryptographic hash value is
// not defined. In situations where an artifact has multiple
// cryptographic hashes, it is up to the implementer to choose which
// hash value to set here; this should be the most secure hash algorithm
// that is suitable for the situation and consistent with the
// corresponding attestation. The implementer can then provide the other
// hash values through an additional set of attribute extensions as they
// deem necessary.
//
// [hash value (see glossary)]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf
export const ARTIFACT_HASH_KEY = ("artifact.hash" as attribute::Key)
// ArtifactPurlKey is the attribute Key conforming to the "artifact.purl"
// semantic conventions. It represents the [Package URL] of the
// [package artifact] provides a standard way to identify and locate the
// packaged artifact.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "pkg:github/package-url/purl-spec@1209109710924",
// "pkg:npm/foo@12.12.3"
//
// [Package URL]: https://github.com/package-url/purl-spec
// [package artifact]: https://slsa.dev/spec/v1.0/terminology#package-model
export const ARTIFACT_PURL_KEY = ("artifact.purl" as attribute::Key)
// ArtifactVersionKey is the attribute Key conforming to the "artifact.version"
// semantic conventions. It represents the version of the artifact.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "v0.1.0", "1.2.1", "122691-build"
export const ARTIFACT_VERSION_KEY = ("artifact.version" as attribute::Key)

// ArtifactAttestationFilename returns an attribute KeyValue conforming to the
// "artifact.attestation.filename" semantic conventions. It represents the
// provenance filename of the built attestation which directly relates to the
// build artifact filename. This filename SHOULD accompany the artifact at
// publish time. See the [SLSA Relationship] specification for more information.
//
// [SLSA Relationship]: https://slsa.dev/spec/v1.0/distributing-provenance#relationship-between-artifacts-and-attestations
export function artifact_attestation_filename(val: string) -> attribute::KeyValue {
    return ARTIFACT_ATTESTATION_FILENAME_KEY.string(val)
}

// ArtifactAttestationHash returns an attribute KeyValue conforming to the
// "artifact.attestation.hash" semantic conventions. It represents the full
// [hash value (see glossary)], of the built attestation. Some envelopes in the
// [software attestation space] also refer to this as the **digest**.
//
// [hash value (see glossary)]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf
// [software attestation space]: https://github.com/in-toto/attestation/tree/main/spec
export function artifact_attestation_hash(val: string) -> attribute::KeyValue {
    return ARTIFACT_ATTESTATION_HASH_KEY.string(val)
}

// ArtifactAttestationID returns an attribute KeyValue conforming to the
// "artifact.attestation.id" semantic conventions. It represents the id of the
// build [software attestation].
//
// [software attestation]: https://slsa.dev/attestation-model
export function artifact_attestation_id(val: string) -> attribute::KeyValue {
    return ARTIFACT_ATTESTATION_ID_KEY.string(val)
}

// ArtifactFilename returns an attribute KeyValue conforming to the
// "artifact.filename" semantic conventions. It represents the human readable
// file name of the artifact, typically generated during build and release
// processes. Often includes the package name and version in the file name.
export function artifact_filename(val: string) -> attribute::KeyValue {
    return ARTIFACT_FILENAME_KEY.string(val)
}

// ArtifactHash returns an attribute KeyValue conforming to the "artifact.hash"
// semantic conventions. It represents the full [hash value (see glossary)],
// often found in checksum.txt on a release of the artifact and used to verify
// package integrity.
//
// [hash value (see glossary)]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf
export function artifact_hash(val: string) -> attribute::KeyValue {
    return ARTIFACT_HASH_KEY.string(val)
}

// ArtifactPurl returns an attribute KeyValue conforming to the "artifact.purl"
// semantic conventions. It represents the [Package URL] of the
// [package artifact] provides a standard way to identify and locate the packaged
// artifact.
//
// [Package URL]: https://github.com/package-url/purl-spec
// [package artifact]: https://slsa.dev/spec/v1.0/terminology#package-model
export function artifact_purl(val: string) -> attribute::KeyValue {
    return ARTIFACT_PURL_KEY.string(val)
}

// ArtifactVersion returns an attribute KeyValue conforming to the
// "artifact.version" semantic conventions. It represents the version of the
// artifact.
export function artifact_version(val: string) -> attribute::KeyValue {
    return ARTIFACT_VERSION_KEY.string(val)
}

// Namespace: aws
// AWSBedrockGuardrailIDKey is the attribute Key conforming to the
// "aws.bedrock.guardrail.id" semantic conventions. It represents the unique
// identifier of the AWS Bedrock Guardrail. A [guardrail] helps safeguard and
// prevent unwanted behavior from model responses or user messages.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "sgi5gkybzqak"
//
// [guardrail]: https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails.html
export const AWS_BEDROCK_GUARDRAIL_ID_KEY = ("aws.bedrock.guardrail.id" as attribute::Key)
// AWSBedrockKnowledgeBaseIDKey is the attribute Key conforming to the
// "aws.bedrock.knowledge_base.id" semantic conventions. It represents the
// unique identifier of the AWS Bedrock Knowledge base. A [knowledge base] is a
// bank of information that can be queried by models to generate more relevant
// responses and augment prompts.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "XFWUPB9PAW"
//
// [knowledge base]: https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base.html
export const AWS_BEDROCK_KNOWLEDGE_BASE_ID_KEY = ("aws.bedrock.knowledge_base.id" as attribute::Key)
// AWSDynamoDBAttributeDefinitionsKey is the attribute Key conforming to the
// "aws.dynamodb.attribute_definitions" semantic conventions. It represents the
// JSON-serialized value of each item in the `AttributeDefinitions` request
// field.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "{ "AttributeName": "string", "AttributeType": "string" }"
export const AWS_DYNAMO_DB_ATTRIBUTE_DEFINITIONS_KEY = ("aws.dynamodb.attribute_definitions" as attribute::Key)
// AWSDynamoDBAttributesToGetKey is the attribute Key conforming to the
// "aws.dynamodb.attributes_to_get" semantic conventions. It represents the
// value of the `AttributesToGet` request parameter.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "lives", "id"
export const AWS_DYNAMO_DB_ATTRIBUTES_TO_GET_KEY = ("aws.dynamodb.attributes_to_get" as attribute::Key)
// AWSDynamoDBConsistentReadKey is the attribute Key conforming to the
// "aws.dynamodb.consistent_read" semantic conventions. It represents the value
// of the `ConsistentRead` request parameter.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const AWS_DYNAMO_DB_CONSISTENT_READ_KEY = ("aws.dynamodb.consistent_read" as attribute::Key)
// AWSDynamoDBConsumedCapacityKey is the attribute Key conforming to the
// "aws.dynamodb.consumed_capacity" semantic conventions. It represents the
// JSON-serialized value of each item in the `ConsumedCapacity` response field.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "{ "CapacityUnits": number, "GlobalSecondaryIndexes": { "string" :
// { "CapacityUnits": number, "ReadCapacityUnits": number, "WriteCapacityUnits":
// number } }, "LocalSecondaryIndexes": { "string" : { "CapacityUnits": number,
// "ReadCapacityUnits": number, "WriteCapacityUnits": number } },
// "ReadCapacityUnits": number, "Table": { "CapacityUnits": number,
// "ReadCapacityUnits": number, "WriteCapacityUnits": number }, "TableName":
// "string", "WriteCapacityUnits": number }"
export const AWS_DYNAMO_DB_CONSUMED_CAPACITY_KEY = ("aws.dynamodb.consumed_capacity" as attribute::Key)
// AWSDynamoDBCountKey is the attribute Key conforming to the
// "aws.dynamodb.count" semantic conventions. It represents the value of the
// `Count` response parameter.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 10
export const AWS_DYNAMO_DB_COUNT_KEY = ("aws.dynamodb.count" as attribute::Key)
// AWSDynamoDBExclusiveStartTableKey is the attribute Key conforming to the
// "aws.dynamodb.exclusive_start_table" semantic conventions. It represents the
// value of the `ExclusiveStartTableName` request parameter.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Users", "CatsTable"
export const AWS_DYNAMO_DB_EXCLUSIVE_START_TABLE_KEY = ("aws.dynamodb.exclusive_start_table" as attribute::Key)
// AWSDynamoDBGlobalSecondaryIndexUpdatesKey is the attribute Key conforming to
// the "aws.dynamodb.global_secondary_index_updates" semantic conventions. It
// represents the JSON-serialized value of each item in the
// `GlobalSecondaryIndexUpdates` request field.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "{ "Create": { "IndexName": "string", "KeySchema": [ {
// "AttributeName": "string", "KeyType": "string" } ], "Projection": {
// "NonKeyAttributes": [ "string" ], "ProjectionType": "string" },
// "ProvisionedThroughput": { "ReadCapacityUnits": number, "WriteCapacityUnits":
// number } }"
export const AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEX_UPDATES_KEY = ("aws.dynamodb.global_secondary_index_updates" as attribute::Key)
// AWSDynamoDBGlobalSecondaryIndexesKey is the attribute Key conforming to the
// "aws.dynamodb.global_secondary_indexes" semantic conventions. It represents
// the JSON-serialized value of each item of the `GlobalSecondaryIndexes`
// request field.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "{ "IndexName": "string", "KeySchema": [ { "AttributeName":
// "string", "KeyType": "string" } ], "Projection": { "NonKeyAttributes": [
// "string" ], "ProjectionType": "string" }, "ProvisionedThroughput": {
// "ReadCapacityUnits": number, "WriteCapacityUnits": number } }"
export const AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEXES_KEY = ("aws.dynamodb.global_secondary_indexes" as attribute::Key)
// AWSDynamoDBIndexNameKey is the attribute Key conforming to the
// "aws.dynamodb.index_name" semantic conventions. It represents the value of
// the `IndexName` request parameter.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "name_to_group"
export const AWS_DYNAMO_DB_INDEX_NAME_KEY = ("aws.dynamodb.index_name" as attribute::Key)
// AWSDynamoDBItemCollectionMetricsKey is the attribute Key conforming to the
// "aws.dynamodb.item_collection_metrics" semantic conventions. It represents
// the JSON-serialized value of the `ItemCollectionMetrics` response field.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "{ "string" : [ { "ItemCollectionKey": { "string" : { "B": blob,
// "BOOL": boolean, "BS": [ blob ], "L": [ "AttributeValue" ], "M": { "string" :
// "AttributeValue" }, "N": "string", "NS": [ "string" ], "NULL": boolean, "S":
// "string", "SS": [ "string" ] } }, "SizeEstimateRangeGB": [ number ] } ] }"
export const AWS_DYNAMO_DB_ITEM_COLLECTION_METRICS_KEY = ("aws.dynamodb.item_collection_metrics" as attribute::Key)
// AWSDynamoDBLimitKey is the attribute Key conforming to the
// "aws.dynamodb.limit" semantic conventions. It represents the value of the
// `Limit` request parameter.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 10
export const AWS_DYNAMO_DB_LIMIT_KEY = ("aws.dynamodb.limit" as attribute::Key)
// AWSDynamoDBLocalSecondaryIndexesKey is the attribute Key conforming to the
// "aws.dynamodb.local_secondary_indexes" semantic conventions. It represents
// the JSON-serialized value of each item of the `LocalSecondaryIndexes` request
// field.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "{ "IndexArn": "string", "IndexName": "string", "IndexSizeBytes":
// number, "ItemCount": number, "KeySchema": [ { "AttributeName": "string",
// "KeyType": "string" } ], "Projection": { "NonKeyAttributes": [ "string" ],
// "ProjectionType": "string" } }"
export const AWS_DYNAMO_DB_LOCAL_SECONDARY_INDEXES_KEY = ("aws.dynamodb.local_secondary_indexes" as attribute::Key)
// AWSDynamoDBProjectionKey is the attribute Key conforming to the
// "aws.dynamodb.projection" semantic conventions. It represents the value of
// the `ProjectionExpression` request parameter.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Title", "Title, Price, Color", "Title, Description, RelatedItems,
// ProductReviews"
export const AWS_DYNAMO_DB_PROJECTION_KEY = ("aws.dynamodb.projection" as attribute::Key)
// AWSDynamoDBProvisionedReadCapacityKey is the attribute Key conforming to the
// "aws.dynamodb.provisioned_read_capacity" semantic conventions. It represents
// the value of the `ProvisionedThroughput.ReadCapacityUnits` request parameter.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0, 2.0
export const AWS_DYNAMO_DB_PROVISIONED_READ_CAPACITY_KEY = ("aws.dynamodb.provisioned_read_capacity" as attribute::Key)
// AWSDynamoDBProvisionedWriteCapacityKey is the attribute Key conforming to the
// "aws.dynamodb.provisioned_write_capacity" semantic conventions. It represents
// the value of the `ProvisionedThroughput.WriteCapacityUnits` request
// parameter.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0, 2.0
export const AWS_DYNAMO_DB_PROVISIONED_WRITE_CAPACITY_KEY = ("aws.dynamodb.provisioned_write_capacity" as attribute::Key)
// AWSDynamoDBScanForwardKey is the attribute Key conforming to the
// "aws.dynamodb.scan_forward" semantic conventions. It represents the value of
// the `ScanIndexForward` request parameter.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const AWS_DYNAMO_DB_SCAN_FORWARD_KEY = ("aws.dynamodb.scan_forward" as attribute::Key)
// AWSDynamoDBScannedCountKey is the attribute Key conforming to the
// "aws.dynamodb.scanned_count" semantic conventions. It represents the value of
// the `ScannedCount` response parameter.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 50
export const AWS_DYNAMO_DB_SCANNED_COUNT_KEY = ("aws.dynamodb.scanned_count" as attribute::Key)
// AWSDynamoDBSegmentKey is the attribute Key conforming to the
// "aws.dynamodb.segment" semantic conventions. It represents the value of the
// `Segment` request parameter.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 10
export const AWS_DYNAMO_DB_SEGMENT_KEY = ("aws.dynamodb.segment" as attribute::Key)
// AWSDynamoDBSelectKey is the attribute Key conforming to the
// "aws.dynamodb.select" semantic conventions. It represents the value of the
// `Select` request parameter.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "ALL_ATTRIBUTES", "COUNT"
export const AWS_DYNAMO_DB_SELECT_KEY = ("aws.dynamodb.select" as attribute::Key)
// AWSDynamoDBTableCountKey is the attribute Key conforming to the
// "aws.dynamodb.table_count" semantic conventions. It represents the number of
// items in the `TableNames` response parameter.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 20
export const AWS_DYNAMO_DB_TABLE_COUNT_KEY = ("aws.dynamodb.table_count" as attribute::Key)
// AWSDynamoDBTableNamesKey is the attribute Key conforming to the
// "aws.dynamodb.table_names" semantic conventions. It represents the keys in
// the `RequestItems` object field.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Users", "Cats"
export const AWS_DYNAMO_DB_TABLE_NAMES_KEY = ("aws.dynamodb.table_names" as attribute::Key)
// AWSDynamoDBTotalSegmentsKey is the attribute Key conforming to the
// "aws.dynamodb.total_segments" semantic conventions. It represents the value
// of the `TotalSegments` request parameter.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 100
export const AWS_DYNAMO_DB_TOTAL_SEGMENTS_KEY = ("aws.dynamodb.total_segments" as attribute::Key)
// AWSECSClusterARNKey is the attribute Key conforming to the
// "aws.ecs.cluster.arn" semantic conventions. It represents the ARN of an
// [ECS cluster].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:ecs:us-west-2:123456789123:cluster/my-cluster"
//
// [ECS cluster]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/clusters.html
export const AWSECS_CLUSTER_ARN_KEY = ("aws.ecs.cluster.arn" as attribute::Key)
// AWSECSContainerARNKey is the attribute Key conforming to the
// "aws.ecs.container.arn" semantic conventions. It represents the Amazon
// Resource Name (ARN) of an [ECS container instance].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "arn:aws:ecs:us-west-1:123456789123:container/32624152-9086-4f0e-acae-1a75b14fe4d9"
//
// [ECS container instance]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ECS_instances.html
export const AWSECS_CONTAINER_ARN_KEY = ("aws.ecs.container.arn" as attribute::Key)
// AWSECSLaunchtypeKey is the attribute Key conforming to the
// "aws.ecs.launchtype" semantic conventions. It represents the [launch type]
// for an ECS task.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [launch type]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/launch_types.html
export const AWSECS_LAUNCHTYPE_KEY = ("aws.ecs.launchtype" as attribute::Key)
// AWSECSTaskARNKey is the attribute Key conforming to the "aws.ecs.task.arn"
// semantic conventions. It represents the ARN of a running [ECS task].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "arn:aws:ecs:us-west-1:123456789123:task/10838bed-421f-43ef-870a-f43feacbbb5b",
// "arn:aws:ecs:us-west-1:123456789123:task/my-cluster/task-id/23ebb8ac-c18f-46c6-8bbe-d55d0e37cfbd"
//
// [ECS task]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-account-settings.html#ecs-resource-ids
export const AWSECS_TASK_ARN_KEY = ("aws.ecs.task.arn" as attribute::Key)
// AWSECSTaskFamilyKey is the attribute Key conforming to the
// "aws.ecs.task.family" semantic conventions. It represents the family name of
// the [ECS task definition] used to create the ECS task.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry-family"
//
// [ECS task definition]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_definitions.html
export const AWSECS_TASK_FAMILY_KEY = ("aws.ecs.task.family" as attribute::Key)
// AWSECSTaskIDKey is the attribute Key conforming to the "aws.ecs.task.id"
// semantic conventions. It represents the ID of a running ECS task. The ID MUST
// be extracted from `task.arn`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "10838bed-421f-43ef-870a-f43feacbbb5b",
// "23ebb8ac-c18f-46c6-8bbe-d55d0e37cfbd"
export const AWSECS_TASK_ID_KEY = ("aws.ecs.task.id" as attribute::Key)
// AWSECSTaskRevisionKey is the attribute Key conforming to the
// "aws.ecs.task.revision" semantic conventions. It represents the revision for
// the task definition used to create the ECS task.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "8", "26"
export const AWSECS_TASK_REVISION_KEY = ("aws.ecs.task.revision" as attribute::Key)
// AWSEKSClusterARNKey is the attribute Key conforming to the
// "aws.eks.cluster.arn" semantic conventions. It represents the ARN of an EKS
// cluster.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:ecs:us-west-2:123456789123:cluster/my-cluster"
export const AWSEKS_CLUSTER_ARN_KEY = ("aws.eks.cluster.arn" as attribute::Key)
// AWSExtendedRequestIDKey is the attribute Key conforming to the
// "aws.extended_request_id" semantic conventions. It represents the AWS
// extended request ID as returned in the response header `x-amz-id-2`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "wzHcyEWfmOGDIE5QOhTAqFDoDWP3y8IUvpNINCwL9N4TEHbUw0/gZJ+VZTmCNCWR7fezEN3eCiQ="
export const AWS_EXTENDED_REQUEST_ID_KEY = ("aws.extended_request_id" as attribute::Key)
// AWSKinesisStreamNameKey is the attribute Key conforming to the
// "aws.kinesis.stream_name" semantic conventions. It represents the name of the
// AWS Kinesis [stream] the request refers to. Corresponds to the
// `--stream-name` parameter of the Kinesis [describe-stream] operation.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "some-stream-name"
//
// [stream]: https://docs.aws.amazon.com/streams/latest/dev/introduction.html
// [describe-stream]: https://docs.aws.amazon.com/cli/latest/reference/kinesis/describe-stream.html
export const AWS_KINESIS_STREAM_NAME_KEY = ("aws.kinesis.stream_name" as attribute::Key)
// AWSLambdaInvokedARNKey is the attribute Key conforming to the
// "aws.lambda.invoked_arn" semantic conventions. It represents the full invoked
// ARN as provided on the `Context` passed to the function (
// `Lambda-Runtime-Invoked-Function-Arn` header on the
// `/runtime/invocation/next` applicable).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:lambda:us-east-1:123456:function:myfunction:myalias"
// Note: This may be different from `cloud.resource_id` if an alias is involved.
export const AWS_LAMBDA_INVOKED_ARN_KEY = ("aws.lambda.invoked_arn" as attribute::Key)
// AWSLambdaResourceMappingIDKey is the attribute Key conforming to the
// "aws.lambda.resource_mapping.id" semantic conventions. It represents the UUID
// of the [AWS Lambda EvenSource Mapping]. An event source is mapped to a lambda
// function. It's contents are read by Lambda and used to trigger a function.
// This isn't available in the lambda execution context or the lambda runtime
// environtment. This is going to be populated by the AWS SDK for each language
// when that UUID is present. Some of these operations are
// Create/Delete/Get/List/Update EventSourceMapping.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "587ad24b-03b9-4413-8202-bbd56b36e5b7"
//
// [AWS Lambda EvenSource Mapping]: https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/aws-resource-lambda-eventsourcemapping.html
export const AWS_LAMBDA_RESOURCE_MAPPING_ID_KEY = ("aws.lambda.resource_mapping.id" as attribute::Key)
// AWSLogGroupARNsKey is the attribute Key conforming to the
// "aws.log.group.arns" semantic conventions. It represents the Amazon Resource
// Name(s) (ARN) of the AWS log group(s).
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:logs:us-west-1:123456789012:log-group:/aws/my/group:*"
// Note: See the [log group ARN format documentation].
//
// [log group ARN format documentation]: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/iam-access-control-overview-cwl.html#CWL_ARN_Format
export const AWS_LOG_GROUP_AR_NS_KEY = ("aws.log.group.arns" as attribute::Key)
// AWSLogGroupNamesKey is the attribute Key conforming to the
// "aws.log.group.names" semantic conventions. It represents the name(s) of the
// AWS log group(s) an application is writing to.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/aws/lambda/my-function", "opentelemetry-service"
// Note: Multiple log groups must be supported for cases like multi-container
// applications, where a single application has sidecar containers, and each
// write to their own log group.
export const AWS_LOG_GROUP_NAMES_KEY = ("aws.log.group.names" as attribute::Key)
// AWSLogStreamARNsKey is the attribute Key conforming to the
// "aws.log.stream.arns" semantic conventions. It represents the ARN(s) of the
// AWS log stream(s).
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "arn:aws:logs:us-west-1:123456789012:log-group:/aws/my/group:log-stream:logs/main/10838bed-421f-43ef-870a-f43feacbbb5b"
// Note: See the [log stream ARN format documentation]. One log group can
// contain several log streams, so these ARNs necessarily identify both a log
// group and a log stream.
//
// [log stream ARN format documentation]: https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/iam-access-control-overview-cwl.html#CWL_ARN_Format
export const AWS_LOG_STREAM_AR_NS_KEY = ("aws.log.stream.arns" as attribute::Key)
// AWSLogStreamNamesKey is the attribute Key conforming to the
// "aws.log.stream.names" semantic conventions. It represents the name(s) of the
// AWS log stream(s) an application is writing to.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "logs/main/10838bed-421f-43ef-870a-f43feacbbb5b"
export const AWS_LOG_STREAM_NAMES_KEY = ("aws.log.stream.names" as attribute::Key)
// AWSRequestIDKey is the attribute Key conforming to the "aws.request_id"
// semantic conventions. It represents the AWS request ID as returned in the
// response headers `x-amzn-requestid`, `x-amzn-request-id` or
// `x-amz-request-id`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "79b9da39-b7ae-508a-a6bc-864b2829c622", "C9ER4AJX75574TDJ"
export const AWS_REQUEST_ID_KEY = ("aws.request_id" as attribute::Key)
// AWSS3BucketKey is the attribute Key conforming to the "aws.s3.bucket"
// semantic conventions. It represents the S3 bucket name the request refers to.
// Corresponds to the `--bucket` parameter of the [S3 API] operations.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "some-bucket-name"
// Note: The `bucket` attribute is applicable to all S3 operations that
// reference a bucket, i.e. that require the bucket name as a mandatory
// parameter.
// This applies to almost all S3 operations except `list-buckets`.
//
// [S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/index.html
export const AWSS3_BUCKET_KEY = ("aws.s3.bucket" as attribute::Key)
// AWSS3CopySourceKey is the attribute Key conforming to the
// "aws.s3.copy_source" semantic conventions. It represents the source object
// (in the form `bucket`/`key`) for the copy operation.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "someFile.yml"
// Note: The `copy_source` attribute applies to S3 copy operations and
// corresponds to the `--copy-source` parameter
// of the [copy-object operation within the S3 API].
// This applies in particular to the following operations:
//
//   - [copy-object]
//   - [upload-part-copy]
//
//
// [copy-object operation within the S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/copy-object.html
// [copy-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/copy-object.html
// [upload-part-copy]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part-copy.html
export const AWSS3_COPY_SOURCE_KEY = ("aws.s3.copy_source" as attribute::Key)
// AWSS3DeleteKey is the attribute Key conforming to the "aws.s3.delete"
// semantic conventions. It represents the delete request container that
// specifies the objects to be deleted.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "Objects=[{Key=string,VersionId=string},{Key=string,VersionId=string}],Quiet=boolean"
// Note: The `delete` attribute is only applicable to the [delete-object]
// operation.
// The `delete` attribute corresponds to the `--delete` parameter of the
// [delete-objects operation within the S3 API].
//
// [delete-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/delete-object.html
// [delete-objects operation within the S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/delete-objects.html
export const AWSS3_DELETE_KEY = ("aws.s3.delete" as attribute::Key)
// AWSS3KeyKey is the attribute Key conforming to the "aws.s3.key" semantic
// conventions. It represents the S3 object key the request refers to.
// Corresponds to the `--key` parameter of the [S3 API] operations.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "someFile.yml"
// Note: The `key` attribute is applicable to all object-related S3 operations,
// i.e. that require the object key as a mandatory parameter.
// This applies in particular to the following operations:
//
//   - [copy-object]
//   - [delete-object]
//   - [get-object]
//   - [head-object]
//   - [put-object]
//   - [restore-object]
//   - [select-object-content]
//   - [abort-multipart-upload]
//   - [complete-multipart-upload]
//   - [create-multipart-upload]
//   - [list-parts]
//   - [upload-part]
//   - [upload-part-copy]
//
//
// [S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/index.html
// [copy-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/copy-object.html
// [delete-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/delete-object.html
// [get-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/get-object.html
// [head-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/head-object.html
// [put-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/put-object.html
// [restore-object]: https://docs.aws.amazon.com/cli/latest/reference/s3api/restore-object.html
// [select-object-content]: https://docs.aws.amazon.com/cli/latest/reference/s3api/select-object-content.html
// [abort-multipart-upload]: https://docs.aws.amazon.com/cli/latest/reference/s3api/abort-multipart-upload.html
// [complete-multipart-upload]: https://docs.aws.amazon.com/cli/latest/reference/s3api/complete-multipart-upload.html
// [create-multipart-upload]: https://docs.aws.amazon.com/cli/latest/reference/s3api/create-multipart-upload.html
// [list-parts]: https://docs.aws.amazon.com/cli/latest/reference/s3api/list-parts.html
// [upload-part]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part.html
// [upload-part-copy]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part-copy.html
export const AWSS3_KEY_KEY = ("aws.s3.key" as attribute::Key)
// AWSS3PartNumberKey is the attribute Key conforming to the
// "aws.s3.part_number" semantic conventions. It represents the part number of
// the part being uploaded in a multipart-upload operation. This is a positive
// integer between 1 and 10,000.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 3456
// Note: The `part_number` attribute is only applicable to the [upload-part]
// and [upload-part-copy] operations.
// The `part_number` attribute corresponds to the `--part-number` parameter of
// the
// [upload-part operation within the S3 API].
//
// [upload-part]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part.html
// [upload-part-copy]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part-copy.html
// [upload-part operation within the S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part.html
export const AWSS3_PART_NUMBER_KEY = ("aws.s3.part_number" as attribute::Key)
// AWSS3UploadIDKey is the attribute Key conforming to the "aws.s3.upload_id"
// semantic conventions. It represents the upload ID that identifies the
// multipart upload.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "dfRtDYWFbkRONycy.Yxwh66Yjlx.cph0gtNBtJ"
// Note: The `upload_id` attribute applies to S3 multipart-upload operations and
// corresponds to the `--upload-id` parameter
// of the [S3 API] multipart operations.
// This applies in particular to the following operations:
//
//   - [abort-multipart-upload]
//   - [complete-multipart-upload]
//   - [list-parts]
//   - [upload-part]
//   - [upload-part-copy]
//
//
// [S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/index.html
// [abort-multipart-upload]: https://docs.aws.amazon.com/cli/latest/reference/s3api/abort-multipart-upload.html
// [complete-multipart-upload]: https://docs.aws.amazon.com/cli/latest/reference/s3api/complete-multipart-upload.html
// [list-parts]: https://docs.aws.amazon.com/cli/latest/reference/s3api/list-parts.html
// [upload-part]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part.html
// [upload-part-copy]: https://docs.aws.amazon.com/cli/latest/reference/s3api/upload-part-copy.html
export const AWSS3_UPLOAD_ID_KEY = ("aws.s3.upload_id" as attribute::Key)
// AWSSecretsmanagerSecretARNKey is the attribute Key conforming to the
// "aws.secretsmanager.secret.arn" semantic conventions. It represents the ARN
// of the Secret stored in the Secrets Mangger.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "arn:aws:secretsmanager:us-east-1:123456789012:secret:SecretName-6RandomCharacters"
export const AWS_SECRETSMANAGER_SECRET_ARN_KEY = ("aws.secretsmanager.secret.arn" as attribute::Key)
// AWSSNSTopicARNKey is the attribute Key conforming to the "aws.sns.topic.arn"
// semantic conventions. It represents the ARN of the AWS SNS Topic. An Amazon
// SNS [topic] is a logical access point that acts as a communication channel.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:sns:us-east-1:123456789012:mystack-mytopic-NZJ5JSMVGFIE"
//
// [topic]: https://docs.aws.amazon.com/sns/latest/dg/sns-create-topic.html
export const AWSSNS_TOPIC_ARN_KEY = ("aws.sns.topic.arn" as attribute::Key)
// AWSSQSQueueURLKey is the attribute Key conforming to the "aws.sqs.queue.url"
// semantic conventions. It represents the URL of the AWS SQS Queue. It's a
// unique identifier for a queue in Amazon Simple Queue Service (SQS) and is
// used to access the queue and perform actions on it.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "https://sqs.us-east-1.amazonaws.com/123456789012/MyQueue"
export const AWSSQS_QUEUE_URL_KEY = ("aws.sqs.queue.url" as attribute::Key)
// AWSStepFunctionsActivityARNKey is the attribute Key conforming to the
// "aws.step_functions.activity.arn" semantic conventions. It represents the ARN
// of the AWS Step Functions Activity.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:states:us-east-1:123456789012:activity:get-greeting"
export const AWS_STEP_FUNCTIONS_ACTIVITY_ARN_KEY = ("aws.step_functions.activity.arn" as attribute::Key)
// AWSStepFunctionsStateMachineARNKey is the attribute Key conforming to the
// "aws.step_functions.state_machine.arn" semantic conventions. It represents
// the ARN of the AWS Step Functions State Machine.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "arn:aws:states:us-east-1:123456789012:stateMachine:myStateMachine:1"
export const AWS_STEP_FUNCTIONS_STATE_MACHINE_ARN_KEY = ("aws.step_functions.state_machine.arn" as attribute::Key)

// AWSBedrockGuardrailID returns an attribute KeyValue conforming to the
// "aws.bedrock.guardrail.id" semantic conventions. It represents the unique
// identifier of the AWS Bedrock Guardrail. A [guardrail] helps safeguard and
// prevent unwanted behavior from model responses or user messages.
//
// [guardrail]: https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails.html
export function aws_bedrock_guardrail_id(val: string) -> attribute::KeyValue {
    return AWS_BEDROCK_GUARDRAIL_ID_KEY.string(val)
}

// AWSBedrockKnowledgeBaseID returns an attribute KeyValue conforming to the
// "aws.bedrock.knowledge_base.id" semantic conventions. It represents the unique
// identifier of the AWS Bedrock Knowledge base. A [knowledge base] is a bank of
// information that can be queried by models to generate more relevant responses
// and augment prompts.
//
// [knowledge base]: https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base.html
export function aws_bedrock_knowledge_base_id(val: string) -> attribute::KeyValue {
    return AWS_BEDROCK_KNOWLEDGE_BASE_ID_KEY.string(val)
}

// AWSDynamoDBAttributeDefinitions returns an attribute KeyValue conforming to
// the "aws.dynamodb.attribute_definitions" semantic conventions. It represents
// the JSON-serialized value of each item in the `AttributeDefinitions` request
// field.
export function aws_dynamo_db_attribute_definitions(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_ATTRIBUTE_DEFINITIONS_KEY.string_slice(val)
}

// AWSDynamoDBAttributesToGet returns an attribute KeyValue conforming to the
// "aws.dynamodb.attributes_to_get" semantic conventions. It represents the value
// of the `AttributesToGet` request parameter.
export function aws_dynamo_db_attributes_to_get(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_ATTRIBUTES_TO_GET_KEY.string_slice(val)
}

// AWSDynamoDBConsistentRead returns an attribute KeyValue conforming to the
// "aws.dynamodb.consistent_read" semantic conventions. It represents the value
// of the `ConsistentRead` request parameter.
export function aws_dynamo_db_consistent_read(val: boolean) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_CONSISTENT_READ_KEY.bool(val)
}

// AWSDynamoDBConsumedCapacity returns an attribute KeyValue conforming to the
// "aws.dynamodb.consumed_capacity" semantic conventions. It represents the
// JSON-serialized value of each item in the `ConsumedCapacity` response field.
export function aws_dynamo_db_consumed_capacity(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_CONSUMED_CAPACITY_KEY.string_slice(val)
}

// AWSDynamoDBCount returns an attribute KeyValue conforming to the
// "aws.dynamodb.count" semantic conventions. It represents the value of the
// `Count` response parameter.
export function aws_dynamo_db_count(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_COUNT_KEY.int(val)
}

// AWSDynamoDBExclusiveStartTable returns an attribute KeyValue conforming to the
// "aws.dynamodb.exclusive_start_table" semantic conventions. It represents the
// value of the `ExclusiveStartTableName` request parameter.
export function aws_dynamo_db_exclusive_start_table(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_EXCLUSIVE_START_TABLE_KEY.string(val)
}

// AWSDynamoDBGlobalSecondaryIndexUpdates returns an attribute KeyValue
// conforming to the "aws.dynamodb.global_secondary_index_updates" semantic
// conventions. It represents the JSON-serialized value of each item in the
// `GlobalSecondaryIndexUpdates` request field.
export function aws_dynamo_db_global_secondary_index_updates(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEX_UPDATES_KEY.string_slice(val)
}

// AWSDynamoDBGlobalSecondaryIndexes returns an attribute KeyValue conforming to
// the "aws.dynamodb.global_secondary_indexes" semantic conventions. It
// represents the JSON-serialized value of each item of the
// `GlobalSecondaryIndexes` request field.
export function aws_dynamo_db_global_secondary_indexes(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_GLOBAL_SECONDARY_INDEXES_KEY.string_slice(val)
}

// AWSDynamoDBIndexName returns an attribute KeyValue conforming to the
// "aws.dynamodb.index_name" semantic conventions. It represents the value of the
// `IndexName` request parameter.
export function aws_dynamo_db_index_name(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_INDEX_NAME_KEY.string(val)
}

// AWSDynamoDBItemCollectionMetrics returns an attribute KeyValue conforming to
// the "aws.dynamodb.item_collection_metrics" semantic conventions. It represents
// the JSON-serialized value of the `ItemCollectionMetrics` response field.
export function aws_dynamo_db_item_collection_metrics(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_ITEM_COLLECTION_METRICS_KEY.string(val)
}

// AWSDynamoDBLimit returns an attribute KeyValue conforming to the
// "aws.dynamodb.limit" semantic conventions. It represents the value of the
// `Limit` request parameter.
export function aws_dynamo_db_limit(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_LIMIT_KEY.int(val)
}

// AWSDynamoDBLocalSecondaryIndexes returns an attribute KeyValue conforming to
// the "aws.dynamodb.local_secondary_indexes" semantic conventions. It represents
// the JSON-serialized value of each item of the `LocalSecondaryIndexes` request
// field.
export function aws_dynamo_db_local_secondary_indexes(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_LOCAL_SECONDARY_INDEXES_KEY.string_slice(val)
}

// AWSDynamoDBProjection returns an attribute KeyValue conforming to the
// "aws.dynamodb.projection" semantic conventions. It represents the value of the
// `ProjectionExpression` request parameter.
export function aws_dynamo_db_projection(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_PROJECTION_KEY.string(val)
}

// AWSDynamoDBProvisionedReadCapacity returns an attribute KeyValue conforming to
// the "aws.dynamodb.provisioned_read_capacity" semantic conventions. It
// represents the value of the `ProvisionedThroughput.ReadCapacityUnits` request
// parameter.
export function aws_dynamo_db_provisioned_read_capacity(val: float) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_PROVISIONED_READ_CAPACITY_KEY.float64(val)
}

// AWSDynamoDBProvisionedWriteCapacity returns an attribute KeyValue conforming
// to the "aws.dynamodb.provisioned_write_capacity" semantic conventions. It
// represents the value of the `ProvisionedThroughput.WriteCapacityUnits` request
// parameter.
export function aws_dynamo_db_provisioned_write_capacity(val: float) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_PROVISIONED_WRITE_CAPACITY_KEY.float64(val)
}

// AWSDynamoDBScanForward returns an attribute KeyValue conforming to the
// "aws.dynamodb.scan_forward" semantic conventions. It represents the value of
// the `ScanIndexForward` request parameter.
export function aws_dynamo_db_scan_forward(val: boolean) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SCAN_FORWARD_KEY.bool(val)
}

// AWSDynamoDBScannedCount returns an attribute KeyValue conforming to the
// "aws.dynamodb.scanned_count" semantic conventions. It represents the value of
// the `ScannedCount` response parameter.
export function aws_dynamo_db_scanned_count(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SCANNED_COUNT_KEY.int(val)
}

// AWSDynamoDBSegment returns an attribute KeyValue conforming to the
// "aws.dynamodb.segment" semantic conventions. It represents the value of the
// `Segment` request parameter.
export function aws_dynamo_db_segment(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SEGMENT_KEY.int(val)
}

// AWSDynamoDBSelect returns an attribute KeyValue conforming to the
// "aws.dynamodb.select" semantic conventions. It represents the value of the
// `Select` request parameter.
export function aws_dynamo_db_select(val: string) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_SELECT_KEY.string(val)
}

// AWSDynamoDBTableCount returns an attribute KeyValue conforming to the
// "aws.dynamodb.table_count" semantic conventions. It represents the number of
// items in the `TableNames` response parameter.
export function aws_dynamo_db_table_count(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_TABLE_COUNT_KEY.int(val)
}

// AWSDynamoDBTableNames returns an attribute KeyValue conforming to the
// "aws.dynamodb.table_names" semantic conventions. It represents the keys in the
// `RequestItems` object field.
export function aws_dynamo_db_table_names(val: [string]...) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_TABLE_NAMES_KEY.string_slice(val)
}

// AWSDynamoDBTotalSegments returns an attribute KeyValue conforming to the
// "aws.dynamodb.total_segments" semantic conventions. It represents the value of
// the `TotalSegments` request parameter.
export function aws_dynamo_db_total_segments(val: integer) -> attribute::KeyValue {
    return AWS_DYNAMO_DB_TOTAL_SEGMENTS_KEY.int(val)
}

// AWSECSClusterARN returns an attribute KeyValue conforming to the
// "aws.ecs.cluster.arn" semantic conventions. It represents the ARN of an
// [ECS cluster].
//
// [ECS cluster]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/clusters.html
export function awsecs_cluster_arn(val: string) -> attribute::KeyValue {
    return AWSECS_CLUSTER_ARN_KEY.string(val)
}

// AWSECSContainerARN returns an attribute KeyValue conforming to the
// "aws.ecs.container.arn" semantic conventions. It represents the Amazon
// Resource Name (ARN) of an [ECS container instance].
//
// [ECS container instance]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ECS_instances.html
export function awsecs_container_arn(val: string) -> attribute::KeyValue {
    return AWSECS_CONTAINER_ARN_KEY.string(val)
}

// AWSECSTaskARN returns an attribute KeyValue conforming to the
// "aws.ecs.task.arn" semantic conventions. It represents the ARN of a running
// [ECS task].
//
// [ECS task]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-account-settings.html#ecs-resource-ids
export function awsecs_task_arn(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_ARN_KEY.string(val)
}

// AWSECSTaskFamily returns an attribute KeyValue conforming to the
// "aws.ecs.task.family" semantic conventions. It represents the family name of
// the [ECS task definition] used to create the ECS task.
//
// [ECS task definition]: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_definitions.html
export function awsecs_task_family(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_FAMILY_KEY.string(val)
}

// AWSECSTaskID returns an attribute KeyValue conforming to the "aws.ecs.task.id"
// semantic conventions. It represents the ID of a running ECS task. The ID MUST
// be extracted from `task.arn`.
export function awsecs_task_id(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_ID_KEY.string(val)
}

// AWSECSTaskRevision returns an attribute KeyValue conforming to the
// "aws.ecs.task.revision" semantic conventions. It represents the revision for
// the task definition used to create the ECS task.
export function awsecs_task_revision(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_REVISION_KEY.string(val)
}

// AWSEKSClusterARN returns an attribute KeyValue conforming to the
// "aws.eks.cluster.arn" semantic conventions. It represents the ARN of an EKS
// cluster.
export function awseks_cluster_arn(val: string) -> attribute::KeyValue {
    return AWSEKS_CLUSTER_ARN_KEY.string(val)
}

// AWSExtendedRequestID returns an attribute KeyValue conforming to the
// "aws.extended_request_id" semantic conventions. It represents the AWS extended
// request ID as returned in the response header `x-amz-id-2`.
export function aws_extended_request_id(val: string) -> attribute::KeyValue {
    return AWS_EXTENDED_REQUEST_ID_KEY.string(val)
}

// AWSKinesisStreamName returns an attribute KeyValue conforming to the
// "aws.kinesis.stream_name" semantic conventions. It represents the name of the
// AWS Kinesis [stream] the request refers to. Corresponds to the `--stream-name`
//
//	parameter of the Kinesis [describe-stream] operation.
//
// [stream]: https://docs.aws.amazon.com/streams/latest/dev/introduction.html
//
// [describe-stream]: https://docs.aws.amazon.com/cli/latest/reference/kinesis/describe-stream.html
export function aws_kinesis_stream_name(val: string) -> attribute::KeyValue {
    return AWS_KINESIS_STREAM_NAME_KEY.string(val)
}

// AWSLambdaInvokedARN returns an attribute KeyValue conforming to the
// "aws.lambda.invoked_arn" semantic conventions. It represents the full invoked
// ARN as provided on the `Context` passed to the function (
// `Lambda-Runtime-Invoked-Function-Arn` header on the `/runtime/invocation/next`
//
//	applicable).
export function aws_lambda_invoked_arn(val: string) -> attribute::KeyValue {
    return AWS_LAMBDA_INVOKED_ARN_KEY.string(val)
}

// AWSLambdaResourceMappingID returns an attribute KeyValue conforming to the
// "aws.lambda.resource_mapping.id" semantic conventions. It represents the UUID
// of the [AWS Lambda EvenSource Mapping]. An event source is mapped to a lambda
// function. It's contents are read by Lambda and used to trigger a function.
// This isn't available in the lambda execution context or the lambda runtime
// environtment. This is going to be populated by the AWS SDK for each language
// when that UUID is present. Some of these operations are
// Create/Delete/Get/List/Update EventSourceMapping.
//
// [AWS Lambda EvenSource Mapping]: https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/aws-resource-lambda-eventsourcemapping.html
export function aws_lambda_resource_mapping_id(val: string) -> attribute::KeyValue {
    return AWS_LAMBDA_RESOURCE_MAPPING_ID_KEY.string(val)
}

// AWSLogGroupARNs returns an attribute KeyValue conforming to the
// "aws.log.group.arns" semantic conventions. It represents the Amazon Resource
// Name(s) (ARN) of the AWS log group(s).
export function aws_log_group_ar_ns(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_GROUP_AR_NS_KEY.string_slice(val)
}

// AWSLogGroupNames returns an attribute KeyValue conforming to the
// "aws.log.group.names" semantic conventions. It represents the name(s) of the
// AWS log group(s) an application is writing to.
export function aws_log_group_names(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_GROUP_NAMES_KEY.string_slice(val)
}

// AWSLogStreamARNs returns an attribute KeyValue conforming to the
// "aws.log.stream.arns" semantic conventions. It represents the ARN(s) of the
// AWS log stream(s).
export function aws_log_stream_ar_ns(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_STREAM_AR_NS_KEY.string_slice(val)
}

// AWSLogStreamNames returns an attribute KeyValue conforming to the
// "aws.log.stream.names" semantic conventions. It represents the name(s) of the
// AWS log stream(s) an application is writing to.
export function aws_log_stream_names(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_STREAM_NAMES_KEY.string_slice(val)
}

// AWSRequestID returns an attribute KeyValue conforming to the "aws.request_id"
// semantic conventions. It represents the AWS request ID as returned in the
// response headers `x-amzn-requestid`, `x-amzn-request-id` or `x-amz-request-id`
// .
export function aws_request_id(val: string) -> attribute::KeyValue {
    return AWS_REQUEST_ID_KEY.string(val)
}

// AWSS3Bucket returns an attribute KeyValue conforming to the "aws.s3.bucket"
// semantic conventions. It represents the S3 bucket name the request refers to.
// Corresponds to the `--bucket` parameter of the [S3 API] operations.
//
// [S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/index.html
export function awss3_bucket(val: string) -> attribute::KeyValue {
    return AWSS3_BUCKET_KEY.string(val)
}

// AWSS3CopySource returns an attribute KeyValue conforming to the
// "aws.s3.copy_source" semantic conventions. It represents the source object (in
// the form `bucket`/`key`) for the copy operation.
export function awss3_copy_source(val: string) -> attribute::KeyValue {
    return AWSS3_COPY_SOURCE_KEY.string(val)
}

// AWSS3Delete returns an attribute KeyValue conforming to the "aws.s3.delete"
// semantic conventions. It represents the delete request container that
// specifies the objects to be deleted.
export function awss3_delete(val: string) -> attribute::KeyValue {
    return AWSS3_DELETE_KEY.string(val)
}

// AWSS3Key returns an attribute KeyValue conforming to the "aws.s3.key" semantic
// conventions. It represents the S3 object key the request refers to.
// Corresponds to the `--key` parameter of the [S3 API] operations.
//
// [S3 API]: https://docs.aws.amazon.com/cli/latest/reference/s3api/index.html
export function awss3_key(val: string) -> attribute::KeyValue {
    return AWSS3_KEY_KEY.string(val)
}

// AWSS3PartNumber returns an attribute KeyValue conforming to the
// "aws.s3.part_number" semantic conventions. It represents the part number of
// the part being uploaded in a multipart-upload operation. This is a positive
// integer between 1 and 10,000.
export function awss3_part_number(val: integer) -> attribute::KeyValue {
    return AWSS3_PART_NUMBER_KEY.int(val)
}

// AWSS3UploadID returns an attribute KeyValue conforming to the
// "aws.s3.upload_id" semantic conventions. It represents the upload ID that
// identifies the multipart upload.
export function awss3_upload_id(val: string) -> attribute::KeyValue {
    return AWSS3_UPLOAD_ID_KEY.string(val)
}

// AWSSecretsmanagerSecretARN returns an attribute KeyValue conforming to the
// "aws.secretsmanager.secret.arn" semantic conventions. It represents the ARN of
// the Secret stored in the Secrets Mangger.
export function aws_secretsmanager_secret_arn(val: string) -> attribute::KeyValue {
    return AWS_SECRETSMANAGER_SECRET_ARN_KEY.string(val)
}

// AWSSNSTopicARN returns an attribute KeyValue conforming to the
// "aws.sns.topic.arn" semantic conventions. It represents the ARN of the AWS SNS
// Topic. An Amazon SNS [topic] is a logical access point that acts as a
// communication channel.
//
// [topic]: https://docs.aws.amazon.com/sns/latest/dg/sns-create-topic.html
export function awssns_topic_arn(val: string) -> attribute::KeyValue {
    return AWSSNS_TOPIC_ARN_KEY.string(val)
}

// AWSSQSQueueURL returns an attribute KeyValue conforming to the
// "aws.sqs.queue.url" semantic conventions. It represents the URL of the AWS SQS
// Queue. It's a unique identifier for a queue in Amazon Simple Queue Service
// (SQS) and is used to access the queue and perform actions on it.
export function awssqs_queue_url(val: string) -> attribute::KeyValue {
    return AWSSQS_QUEUE_URL_KEY.string(val)
}

// AWSStepFunctionsActivityARN returns an attribute KeyValue conforming to the
// "aws.step_functions.activity.arn" semantic conventions. It represents the ARN
// of the AWS Step Functions Activity.
export function aws_step_functions_activity_arn(val: string) -> attribute::KeyValue {
    return AWS_STEP_FUNCTIONS_ACTIVITY_ARN_KEY.string(val)
}

// AWSStepFunctionsStateMachineARN returns an attribute KeyValue conforming to
// the "aws.step_functions.state_machine.arn" semantic conventions. It represents
// the ARN of the AWS Step Functions State Machine.
export function aws_step_functions_state_machine_arn(val: string) -> attribute::KeyValue {
    return AWS_STEP_FUNCTIONS_STATE_MACHINE_ARN_KEY.string(val)
}

// Enum values for aws.ecs.launchtype
// Amazon EC2
// Stability: development
export let awsecs_launchtype_ec2 = AWSECS_LAUNCHTYPE_KEY.string("ec2")
// Amazon Fargate
// Stability: development
export let awsecs_launchtype_fargate = AWSECS_LAUNCHTYPE_KEY.string("fargate")

// Namespace: azure
// AzureClientIDKey is the attribute Key conforming to the "azure.client.id"
// semantic conventions. It represents the unique identifier of the client
// instance.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "3ba4827d-4422-483f-b59f-85b74211c11d", "storage-client-1"
export const AZURE_CLIENT_ID_KEY = ("azure.client.id" as attribute::Key)
// AzureCosmosDBConnectionModeKey is the attribute Key conforming to the
// "azure.cosmosdb.connection.mode" semantic conventions. It represents the
// cosmos client connection mode.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const AZURE_COSMOS_DB_CONNECTION_MODE_KEY = ("azure.cosmosdb.connection.mode" as attribute::Key)
// AzureCosmosDBConsistencyLevelKey is the attribute Key conforming to the
// "azure.cosmosdb.consistency.level" semantic conventions. It represents the
// account or request [consistency level].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Eventual", "ConsistentPrefix", "BoundedStaleness", "Strong",
// "Session"
//
// [consistency level]: https://learn.microsoft.com/azure/cosmos-db/consistency-levels
export const AZURE_COSMOS_DB_CONSISTENCY_LEVEL_KEY = ("azure.cosmosdb.consistency.level" as attribute::Key)
// AzureCosmosDBOperationContactedRegionsKey is the attribute Key conforming to
// the "azure.cosmosdb.operation.contacted_regions" semantic conventions. It
// represents the list of regions contacted during operation in the order that
// they were contacted. If there is more than one region listed, it indicates
// that the operation was performed on multiple regions i.e. cross-regional
// call.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "North Central US", "Australia East", "Australia Southeast"
// Note: Region name matches the format of `displayName` in [Azure Location API]
//
// [Azure Location API]: https://learn.microsoft.com/rest/api/subscription/subscriptions/list-locations?view=rest-subscription-2021-10-01&tabs=HTTP#location
export const AZURE_COSMOS_DB_OPERATION_CONTACTED_REGIONS_KEY = ("azure.cosmosdb.operation.contacted_regions" as attribute::Key)
// AzureCosmosDBOperationRequestChargeKey is the attribute Key conforming to the
// "azure.cosmosdb.operation.request_charge" semantic conventions. It represents
// the number of request units consumed by the operation.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 46.18, 1.0
export const AZURE_COSMOS_DB_OPERATION_REQUEST_CHARGE_KEY = ("azure.cosmosdb.operation.request_charge" as attribute::Key)
// AzureCosmosDBRequestBodySizeKey is the attribute Key conforming to the
// "azure.cosmosdb.request.body.size" semantic conventions. It represents the
// request payload size in bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const AZURE_COSMOS_DB_REQUEST_BODY_SIZE_KEY = ("azure.cosmosdb.request.body.size" as attribute::Key)
// AzureCosmosDBResponseSubStatusCodeKey is the attribute Key conforming to the
// "azure.cosmosdb.response.sub_status_code" semantic conventions. It represents
// the cosmos DB sub status code.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1000, 1002
export const AZURE_COSMOS_DB_RESPONSE_SUB_STATUS_CODE_KEY = ("azure.cosmosdb.response.sub_status_code" as attribute::Key)
// AzureResourceProviderNamespaceKey is the attribute Key conforming to the
// "azure.resource_provider.namespace" semantic conventions. It represents the
// [Azure Resource Provider Namespace] as recognized by the client.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Microsoft.Storage", "Microsoft.KeyVault", "Microsoft.ServiceBus"
//
// [Azure Resource Provider Namespace]: https://learn.microsoft.com/azure/azure-resource-manager/management/azure-services-resource-providers
export const AZURE_RESOURCE_PROVIDER_NAMESPACE_KEY = ("azure.resource_provider.namespace" as attribute::Key)
// AzureServiceRequestIDKey is the attribute Key conforming to the
// "azure.service.request.id" semantic conventions. It represents the unique
// identifier of the service request. It's generated by the Azure service and
// returned with the response.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "00000000-0000-0000-0000-000000000000"
export const AZURE_SERVICE_REQUEST_ID_KEY = ("azure.service.request.id" as attribute::Key)

// AzureClientID returns an attribute KeyValue conforming to the
// "azure.client.id" semantic conventions. It represents the unique identifier of
// the client instance.
export function azure_client_id(val: string) -> attribute::KeyValue {
    return AZURE_CLIENT_ID_KEY.string(val)
}

// AzureCosmosDBOperationContactedRegions returns an attribute KeyValue
// conforming to the "azure.cosmosdb.operation.contacted_regions" semantic
// conventions. It represents the list of regions contacted during operation in
// the order that they were contacted. If there is more than one region listed,
// it indicates that the operation was performed on multiple regions i.e.
// cross-regional call.
export function azure_cosmos_db_operation_contacted_regions(val: [string]...) -> attribute::KeyValue {
    return AZURE_COSMOS_DB_OPERATION_CONTACTED_REGIONS_KEY.string_slice(val)
}

// AzureCosmosDBOperationRequestCharge returns an attribute KeyValue conforming
// to the "azure.cosmosdb.operation.request_charge" semantic conventions. It
// represents the number of request units consumed by the operation.
export function azure_cosmos_db_operation_request_charge(val: float) -> attribute::KeyValue {
    return AZURE_COSMOS_DB_OPERATION_REQUEST_CHARGE_KEY.float64(val)
}

// AzureCosmosDBRequestBodySize returns an attribute KeyValue conforming to the
// "azure.cosmosdb.request.body.size" semantic conventions. It represents the
// request payload size in bytes.
export function azure_cosmos_db_request_body_size(val: integer) -> attribute::KeyValue {
    return AZURE_COSMOS_DB_REQUEST_BODY_SIZE_KEY.int(val)
}

// AzureCosmosDBResponseSubStatusCode returns an attribute KeyValue conforming to
// the "azure.cosmosdb.response.sub_status_code" semantic conventions. It
// represents the cosmos DB sub status code.
export function azure_cosmos_db_response_sub_status_code(val: integer) -> attribute::KeyValue {
    return AZURE_COSMOS_DB_RESPONSE_SUB_STATUS_CODE_KEY.int(val)
}

// AzureResourceProviderNamespace returns an attribute KeyValue conforming to the
// "azure.resource_provider.namespace" semantic conventions. It represents the
// [Azure Resource Provider Namespace] as recognized by the client.
//
// [Azure Resource Provider Namespace]: https://learn.microsoft.com/azure/azure-resource-manager/management/azure-services-resource-providers
export function azure_resource_provider_namespace(val: string) -> attribute::KeyValue {
    return AZURE_RESOURCE_PROVIDER_NAMESPACE_KEY.string(val)
}

// AzureServiceRequestID returns an attribute KeyValue conforming to the
// "azure.service.request.id" semantic conventions. It represents the unique
// identifier of the service request. It's generated by the Azure service and
// returned with the response.
export function azure_service_request_id(val: string) -> attribute::KeyValue {
    return AZURE_SERVICE_REQUEST_ID_KEY.string(val)
}

// Enum values for azure.cosmosdb.connection.mode
// Gateway (HTTP) connection.
// Stability: development
export let azure_cosmos_db_connection_mode_gateway = AZURE_COSMOS_DB_CONNECTION_MODE_KEY.string("gateway")
// Direct connection.
// Stability: development
export let azure_cosmos_db_connection_mode_direct = AZURE_COSMOS_DB_CONNECTION_MODE_KEY.string("direct")

// Enum values for azure.cosmosdb.consistency.level
// Strong
// Stability: development
export let azure_cosmos_db_consistency_level_strong = AZURE_COSMOS_DB_CONSISTENCY_LEVEL_KEY.string("Strong")
// Bounded Staleness
// Stability: development
export let azure_cosmos_db_consistency_level_bounded_staleness = AZURE_COSMOS_DB_CONSISTENCY_LEVEL_KEY.string("BoundedStaleness")
// Session
// Stability: development
export let azure_cosmos_db_consistency_level_session = AZURE_COSMOS_DB_CONSISTENCY_LEVEL_KEY.string("Session")
// Eventual
// Stability: development
export let azure_cosmos_db_consistency_level_eventual = AZURE_COSMOS_DB_CONSISTENCY_LEVEL_KEY.string("Eventual")
// Consistent Prefix
// Stability: development
export let azure_cosmos_db_consistency_level_consistent_prefix = AZURE_COSMOS_DB_CONSISTENCY_LEVEL_KEY.string("ConsistentPrefix")

// Namespace: browser
// BrowserBrandsKey is the attribute Key conforming to the "browser.brands"
// semantic conventions. It represents the array of brand name and version
// separated by a space.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: " Not A;Brand 99", "Chromium 99", "Chrome 99"
// Note: This value is intended to be taken from the [UA client hints API] (
// `navigator.userAgentData.brands`).
//
// [UA client hints API]: https://wicg.github.io/ua-client-hints/#interface
export const BROWSER_BRANDS_KEY = ("browser.brands" as attribute::Key)
// BrowserLanguageKey is the attribute Key conforming to the "browser.language"
// semantic conventions. It represents the preferred language of the user using
// the browser.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "en", "en-US", "fr", "fr-FR"
// Note: This value is intended to be taken from the Navigator API
// `navigator.language`.
export const BROWSER_LANGUAGE_KEY = ("browser.language" as attribute::Key)
// BrowserMobileKey is the attribute Key conforming to the "browser.mobile"
// semantic conventions. It represents a boolean that is true if the browser is
// running on a mobile device.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: This value is intended to be taken from the [UA client hints API] (
// `navigator.userAgentData.mobile`). If unavailable, this attribute SHOULD be
// left unset.
//
// [UA client hints API]: https://wicg.github.io/ua-client-hints/#interface
export const BROWSER_MOBILE_KEY = ("browser.mobile" as attribute::Key)
// BrowserPlatformKey is the attribute Key conforming to the "browser.platform"
// semantic conventions. It represents the platform on which the browser is
// running.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Windows", "macOS", "Android"
// Note: This value is intended to be taken from the [UA client hints API] (
// `navigator.userAgentData.platform`). If unavailable, the legacy
// `navigator.platform` API SHOULD NOT be used instead and this attribute SHOULD
// be left unset in order for the values to be consistent.
// The list of possible values is defined in the
// [W3C User-Agent Client Hints specification]. Note that some (but not all) of
// these values can overlap with values in the
// [`os.type` and `os.name` attributes]. However, for consistency, the values in
// the `browser.platform` attribute should capture the exact value that the user
// agent provides.
//
// [UA client hints API]: https://wicg.github.io/ua-client-hints/#interface
// [W3C User-Agent Client Hints specification]: https://wicg.github.io/ua-client-hints/#sec-ch-ua-platform
// [`os.type` and `os.name` attributes]: ./os.md
export const BROWSER_PLATFORM_KEY = ("browser.platform" as attribute::Key)

// BrowserBrands returns an attribute KeyValue conforming to the "browser.brands"
// semantic conventions. It represents the array of brand name and version
// separated by a space.
export function browser_brands(val: [string]...) -> attribute::KeyValue {
    return BROWSER_BRANDS_KEY.string_slice(val)
}

// BrowserLanguage returns an attribute KeyValue conforming to the
// "browser.language" semantic conventions. It represents the preferred language
// of the user using the browser.
export function browser_language(val: string) -> attribute::KeyValue {
    return BROWSER_LANGUAGE_KEY.string(val)
}

// BrowserMobile returns an attribute KeyValue conforming to the "browser.mobile"
// semantic conventions. It represents a boolean that is true if the browser is
// running on a mobile device.
export function browser_mobile(val: boolean) -> attribute::KeyValue {
    return BROWSER_MOBILE_KEY.bool(val)
}

// BrowserPlatform returns an attribute KeyValue conforming to the
// "browser.platform" semantic conventions. It represents the platform on which
// the browser is running.
export function browser_platform(val: string) -> attribute::KeyValue {
    return BROWSER_PLATFORM_KEY.string(val)
}

// Namespace: cassandra
// CassandraConsistencyLevelKey is the attribute Key conforming to the
// "cassandra.consistency.level" semantic conventions. It represents the
// consistency level of the query. Based on consistency values from [CQL].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [CQL]: https://docs.datastax.com/en/cassandra-oss/3.0/cassandra/dml/dmlConfigConsistency.html
export const CASSANDRA_CONSISTENCY_LEVEL_KEY = ("cassandra.consistency.level" as attribute::Key)
// CassandraCoordinatorDCKey is the attribute Key conforming to the
// "cassandra.coordinator.dc" semantic conventions. It represents the data
// center of the coordinating node for a query.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: us-west-2
export const CASSANDRA_COORDINATOR_DC_KEY = ("cassandra.coordinator.dc" as attribute::Key)
// CassandraCoordinatorIDKey is the attribute Key conforming to the
// "cassandra.coordinator.id" semantic conventions. It represents the ID of the
// coordinating node for a query.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: be13faa2-8574-4d71-926d-27f16cf8a7af
export const CASSANDRA_COORDINATOR_ID_KEY = ("cassandra.coordinator.id" as attribute::Key)
// CassandraPageSizeKey is the attribute Key conforming to the
// "cassandra.page.size" semantic conventions. It represents the fetch size used
// for paging, i.e. how many rows will be returned at once.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 5000
export const CASSANDRA_PAGE_SIZE_KEY = ("cassandra.page.size" as attribute::Key)
// CassandraQueryIdempotentKey is the attribute Key conforming to the
// "cassandra.query.idempotent" semantic conventions. It represents the whether
// or not the query is idempotent.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const CASSANDRA_QUERY_IDEMPOTENT_KEY = ("cassandra.query.idempotent" as attribute::Key)
// CassandraSpeculativeExecutionCountKey is the attribute Key conforming to the
// "cassandra.speculative_execution.count" semantic conventions. It represents
// the number of times a query was speculatively executed. Not set or `0` if the
// query was not executed speculatively.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0, 2
export const CASSANDRA_SPECULATIVE_EXECUTION_COUNT_KEY = ("cassandra.speculative_execution.count" as attribute::Key)

// CassandraCoordinatorDC returns an attribute KeyValue conforming to the
// "cassandra.coordinator.dc" semantic conventions. It represents the data center
// of the coordinating node for a query.
export function cassandra_coordinator_dc(val: string) -> attribute::KeyValue {
    return CASSANDRA_COORDINATOR_DC_KEY.string(val)
}

// CassandraCoordinatorID returns an attribute KeyValue conforming to the
// "cassandra.coordinator.id" semantic conventions. It represents the ID of the
// coordinating node for a query.
export function cassandra_coordinator_id(val: string) -> attribute::KeyValue {
    return CASSANDRA_COORDINATOR_ID_KEY.string(val)
}

// CassandraPageSize returns an attribute KeyValue conforming to the
// "cassandra.page.size" semantic conventions. It represents the fetch size used
// for paging, i.e. how many rows will be returned at once.
export function cassandra_page_size(val: integer) -> attribute::KeyValue {
    return CASSANDRA_PAGE_SIZE_KEY.int(val)
}

// CassandraQueryIdempotent returns an attribute KeyValue conforming to the
// "cassandra.query.idempotent" semantic conventions. It represents the whether
// or not the query is idempotent.
export function cassandra_query_idempotent(val: boolean) -> attribute::KeyValue {
    return CASSANDRA_QUERY_IDEMPOTENT_KEY.bool(val)
}

// CassandraSpeculativeExecutionCount returns an attribute KeyValue conforming to
// the "cassandra.speculative_execution.count" semantic conventions. It
// represents the number of times a query was speculatively executed. Not set or
// `0` if the query was not executed speculatively.
export function cassandra_speculative_execution_count(val: integer) -> attribute::KeyValue {
    return CASSANDRA_SPECULATIVE_EXECUTION_COUNT_KEY.int(val)
}

// Enum values for cassandra.consistency.level
// All
// Stability: development
export let cassandra_consistency_level_all = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("all")
// Each Quorum
// Stability: development
export let cassandra_consistency_level_each_quorum = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("each_quorum")
// Quorum
// Stability: development
export let cassandra_consistency_level_quorum = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("quorum")
// Local Quorum
// Stability: development
export let cassandra_consistency_level_local_quorum = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("local_quorum")
// One
// Stability: development
export let cassandra_consistency_level_one = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("one")
// Two
// Stability: development
export let cassandra_consistency_level_two = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("two")
// Three
// Stability: development
export let cassandra_consistency_level_three = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("three")
// Local One
// Stability: development
export let cassandra_consistency_level_local_one = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("local_one")
// Any
// Stability: development
export let cassandra_consistency_level_any = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("any")
// Serial
// Stability: development
export let cassandra_consistency_level_serial = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("serial")
// Local Serial
// Stability: development
export let cassandra_consistency_level_local_serial = CASSANDRA_CONSISTENCY_LEVEL_KEY.string("local_serial")

// Namespace: cicd
// CICDPipelineActionNameKey is the attribute Key conforming to the
// "cicd.pipeline.action.name" semantic conventions. It represents the kind of
// action a pipeline run is performing.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "BUILD", "RUN", "SYNC"
export const CICD_PIPELINE_ACTION_NAME_KEY = ("cicd.pipeline.action.name" as attribute::Key)
// CICDPipelineNameKey is the attribute Key conforming to the
// "cicd.pipeline.name" semantic conventions. It represents the human readable
// name of the pipeline within a CI/CD system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Build and Test", "Lint", "Deploy Go Project",
// "deploy_to_environment"
export const CICD_PIPELINE_NAME_KEY = ("cicd.pipeline.name" as attribute::Key)
// CICDPipelineResultKey is the attribute Key conforming to the
// "cicd.pipeline.result" semantic conventions. It represents the result of a
// pipeline run.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "success", "failure", "timeout", "skipped"
export const CICD_PIPELINE_RESULT_KEY = ("cicd.pipeline.result" as attribute::Key)
// CICDPipelineRunIDKey is the attribute Key conforming to the
// "cicd.pipeline.run.id" semantic conventions. It represents the unique
// identifier of a pipeline run within a CI/CD system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "120912"
export const CICD_PIPELINE_RUN_ID_KEY = ("cicd.pipeline.run.id" as attribute::Key)
// CICDPipelineRunStateKey is the attribute Key conforming to the
// "cicd.pipeline.run.state" semantic conventions. It represents the pipeline
// run goes through these states during its lifecycle.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "pending", "executing", "finalizing"
export const CICD_PIPELINE_RUN_STATE_KEY = ("cicd.pipeline.run.state" as attribute::Key)
// CICDPipelineRunURLFullKey is the attribute Key conforming to the
// "cicd.pipeline.run.url.full" semantic conventions. It represents the [URL] of
// the pipeline run, providing the complete address in order to locate and
// identify the pipeline run.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "https://github.com/open-telemetry/semantic-conventions/actions/runs/9753949763?pr=1075"
//
// [URL]: https://wikipedia.org/wiki/URL
export const CICD_PIPELINE_RUN_URL_FULL_KEY = ("cicd.pipeline.run.url.full" as attribute::Key)
// CICDPipelineTaskNameKey is the attribute Key conforming to the
// "cicd.pipeline.task.name" semantic conventions. It represents the human
// readable name of a task within a pipeline. Task here most closely aligns with
// a [computing process] in a pipeline. Other terms for tasks include commands,
// steps, and procedures.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Run GoLang Linter", "Go Build", "go-test", "deploy_binary"
//
// [computing process]: https://wikipedia.org/wiki/Pipeline_(computing)
export const CICD_PIPELINE_TASK_NAME_KEY = ("cicd.pipeline.task.name" as attribute::Key)
// CICDPipelineTaskRunIDKey is the attribute Key conforming to the
// "cicd.pipeline.task.run.id" semantic conventions. It represents the unique
// identifier of a task run within a pipeline.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "12097"
export const CICD_PIPELINE_TASK_RUN_ID_KEY = ("cicd.pipeline.task.run.id" as attribute::Key)
// CICDPipelineTaskRunResultKey is the attribute Key conforming to the
// "cicd.pipeline.task.run.result" semantic conventions. It represents the
// result of a task run.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "success", "failure", "timeout", "skipped"
export const CICD_PIPELINE_TASK_RUN_RESULT_KEY = ("cicd.pipeline.task.run.result" as attribute::Key)
// CICDPipelineTaskRunURLFullKey is the attribute Key conforming to the
// "cicd.pipeline.task.run.url.full" semantic conventions. It represents the
// [URL] of the pipeline task run, providing the complete address in order to
// locate and identify the pipeline task run.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "https://github.com/open-telemetry/semantic-conventions/actions/runs/9753949763/job/26920038674?pr=1075"
//
// [URL]: https://wikipedia.org/wiki/URL
export const CICD_PIPELINE_TASK_RUN_URL_FULL_KEY = ("cicd.pipeline.task.run.url.full" as attribute::Key)
// CICDPipelineTaskTypeKey is the attribute Key conforming to the
// "cicd.pipeline.task.type" semantic conventions. It represents the type of the
// task within a pipeline.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "build", "test", "deploy"
export const CICD_PIPELINE_TASK_TYPE_KEY = ("cicd.pipeline.task.type" as attribute::Key)
// CICDSystemComponentKey is the attribute Key conforming to the
// "cicd.system.component" semantic conventions. It represents the name of a
// component of the CICD system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "controller", "scheduler", "agent"
export const CICD_SYSTEM_COMPONENT_KEY = ("cicd.system.component" as attribute::Key)
// CICDWorkerIDKey is the attribute Key conforming to the "cicd.worker.id"
// semantic conventions. It represents the unique identifier of a worker within
// a CICD system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "abc123", "10.0.1.2", "controller"
export const CICD_WORKER_ID_KEY = ("cicd.worker.id" as attribute::Key)
// CICDWorkerNameKey is the attribute Key conforming to the "cicd.worker.name"
// semantic conventions. It represents the name of a worker within a CICD
// system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "agent-abc", "controller", "Ubuntu LTS"
export const CICD_WORKER_NAME_KEY = ("cicd.worker.name" as attribute::Key)
// CICDWorkerStateKey is the attribute Key conforming to the "cicd.worker.state"
// semantic conventions. It represents the state of a CICD worker / agent.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "idle", "busy", "down"
export const CICD_WORKER_STATE_KEY = ("cicd.worker.state" as attribute::Key)
// CICDWorkerURLFullKey is the attribute Key conforming to the
// "cicd.worker.url.full" semantic conventions. It represents the [URL] of the
// worker, providing the complete address in order to locate and identify the
// worker.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "https://cicd.example.org/worker/abc123"
//
// [URL]: https://wikipedia.org/wiki/URL
export const CICD_WORKER_URL_FULL_KEY = ("cicd.worker.url.full" as attribute::Key)

// CICDPipelineName returns an attribute KeyValue conforming to the
// "cicd.pipeline.name" semantic conventions. It represents the human readable
// name of the pipeline within a CI/CD system.
export function cicd_pipeline_name(val: string) -> attribute::KeyValue {
    return CICD_PIPELINE_NAME_KEY.string(val)
}

// CICDPipelineRunID returns an attribute KeyValue conforming to the
// "cicd.pipeline.run.id" semantic conventions. It represents the unique
// identifier of a pipeline run within a CI/CD system.
export function cicd_pipeline_run_id(val: string) -> attribute::KeyValue {
    return CICD_PIPELINE_RUN_ID_KEY.string(val)
}

// CICDPipelineRunURLFull returns an attribute KeyValue conforming to the
// "cicd.pipeline.run.url.full" semantic conventions. It represents the [URL] of
// the pipeline run, providing the complete address in order to locate and
// identify the pipeline run.
//
// [URL]: https://wikipedia.org/wiki/URL
export function cicd_pipeline_run_url_full(val: string) -> attribute::KeyValue {
    return CICD_PIPELINE_RUN_URL_FULL_KEY.string(val)
}

// CICDPipelineTaskName returns an attribute KeyValue conforming to the
// "cicd.pipeline.task.name" semantic conventions. It represents the human
// readable name of a task within a pipeline. Task here most closely aligns with
// a [computing process] in a pipeline. Other terms for tasks include commands,
// steps, and procedures.
//
// [computing process]: https://wikipedia.org/wiki/Pipeline_(computing)
export function cicd_pipeline_task_name(val: string) -> attribute::KeyValue {
    return CICD_PIPELINE_TASK_NAME_KEY.string(val)
}

// CICDPipelineTaskRunID returns an attribute KeyValue conforming to the
// "cicd.pipeline.task.run.id" semantic conventions. It represents the unique
// identifier of a task run within a pipeline.
export function cicd_pipeline_task_run_id(val: string) -> attribute::KeyValue {
    return CICD_PIPELINE_TASK_RUN_ID_KEY.string(val)
}

// CICDPipelineTaskRunURLFull returns an attribute KeyValue conforming to the
// "cicd.pipeline.task.run.url.full" semantic conventions. It represents the
// [URL] of the pipeline task run, providing the complete address in order to
// locate and identify the pipeline task run.
//
// [URL]: https://wikipedia.org/wiki/URL
export function cicd_pipeline_task_run_url_full(val: string) -> attribute::KeyValue {
    return CICD_PIPELINE_TASK_RUN_URL_FULL_KEY.string(val)
}

// CICDSystemComponent returns an attribute KeyValue conforming to the
// "cicd.system.component" semantic conventions. It represents the name of a
// component of the CICD system.
export function cicd_system_component(val: string) -> attribute::KeyValue {
    return CICD_SYSTEM_COMPONENT_KEY.string(val)
}

// CICDWorkerID returns an attribute KeyValue conforming to the "cicd.worker.id"
// semantic conventions. It represents the unique identifier of a worker within a
// CICD system.
export function cicd_worker_id(val: string) -> attribute::KeyValue {
    return CICD_WORKER_ID_KEY.string(val)
}

// CICDWorkerName returns an attribute KeyValue conforming to the
// "cicd.worker.name" semantic conventions. It represents the name of a worker
// within a CICD system.
export function cicd_worker_name(val: string) -> attribute::KeyValue {
    return CICD_WORKER_NAME_KEY.string(val)
}

// CICDWorkerURLFull returns an attribute KeyValue conforming to the
// "cicd.worker.url.full" semantic conventions. It represents the [URL] of the
// worker, providing the complete address in order to locate and identify the
// worker.
//
// [URL]: https://wikipedia.org/wiki/URL
export function cicd_worker_url_full(val: string) -> attribute::KeyValue {
    return CICD_WORKER_URL_FULL_KEY.string(val)
}

// Enum values for cicd.pipeline.action.name
// The pipeline run is executing a build.
// Stability: development
export let cicd_pipeline_action_name_build = CICD_PIPELINE_ACTION_NAME_KEY.string("BUILD")
// The pipeline run is executing.
// Stability: development
export let cicd_pipeline_action_name_run = CICD_PIPELINE_ACTION_NAME_KEY.string("RUN")
// The pipeline run is executing a sync.
// Stability: development
export let cicd_pipeline_action_name_sync = CICD_PIPELINE_ACTION_NAME_KEY.string("SYNC")

// Enum values for cicd.pipeline.result
// The pipeline run finished successfully.
// Stability: development
export let cicd_pipeline_result_success = CICD_PIPELINE_RESULT_KEY.string("success")
// The pipeline run did not finish successfully, eg. due to a compile error or a
// failing test. Such failures are usually detected by non-zero exit codes of
// the tools executed in the pipeline run.
// Stability: development
export let cicd_pipeline_result_failure = CICD_PIPELINE_RESULT_KEY.string("failure")
// The pipeline run failed due to an error in the CICD system, eg. due to the
// worker being killed.
// Stability: development
export let cicd_pipeline_result_error = CICD_PIPELINE_RESULT_KEY.string("error")
// A timeout caused the pipeline run to be interrupted.
// Stability: development
export let cicd_pipeline_result_timeout = CICD_PIPELINE_RESULT_KEY.string("timeout")
// The pipeline run was cancelled, eg. by a user manually cancelling the
// pipeline run.
// Stability: development
export let cicd_pipeline_result_cancellation = CICD_PIPELINE_RESULT_KEY.string("cancellation")
// The pipeline run was skipped, eg. due to a precondition not being met.
// Stability: development
export let cicd_pipeline_result_skip = CICD_PIPELINE_RESULT_KEY.string("skip")

// Enum values for cicd.pipeline.run.state
// The run pending state spans from the event triggering the pipeline run until
// the execution of the run starts (eg. time spent in a queue, provisioning
// agents, creating run resources).
//
// Stability: development
export let cicd_pipeline_run_state_pending = CICD_PIPELINE_RUN_STATE_KEY.string("pending")
// The executing state spans the execution of any run tasks (eg. build, test).
// Stability: development
export let cicd_pipeline_run_state_executing = CICD_PIPELINE_RUN_STATE_KEY.string("executing")
// The finalizing state spans from when the run has finished executing (eg.
// cleanup of run resources).
// Stability: development
export let cicd_pipeline_run_state_finalizing = CICD_PIPELINE_RUN_STATE_KEY.string("finalizing")

// Enum values for cicd.pipeline.task.run.result
// The task run finished successfully.
// Stability: development
export let cicd_pipeline_task_run_result_success = CICD_PIPELINE_TASK_RUN_RESULT_KEY.string("success")
// The task run did not finish successfully, eg. due to a compile error or a
// failing test. Such failures are usually detected by non-zero exit codes of
// the tools executed in the task run.
// Stability: development
export let cicd_pipeline_task_run_result_failure = CICD_PIPELINE_TASK_RUN_RESULT_KEY.string("failure")
// The task run failed due to an error in the CICD system, eg. due to the worker
// being killed.
// Stability: development
export let cicd_pipeline_task_run_result_error = CICD_PIPELINE_TASK_RUN_RESULT_KEY.string("error")
// A timeout caused the task run to be interrupted.
// Stability: development
export let cicd_pipeline_task_run_result_timeout = CICD_PIPELINE_TASK_RUN_RESULT_KEY.string("timeout")
// The task run was cancelled, eg. by a user manually cancelling the task run.
// Stability: development
export let cicd_pipeline_task_run_result_cancellation = CICD_PIPELINE_TASK_RUN_RESULT_KEY.string("cancellation")
// The task run was skipped, eg. due to a precondition not being met.
// Stability: development
export let cicd_pipeline_task_run_result_skip = CICD_PIPELINE_TASK_RUN_RESULT_KEY.string("skip")

// Enum values for cicd.pipeline.task.type
// build
// Stability: development
export let cicd_pipeline_task_type_build = CICD_PIPELINE_TASK_TYPE_KEY.string("build")
// test
// Stability: development
export let cicd_pipeline_task_type_test = CICD_PIPELINE_TASK_TYPE_KEY.string("test")
// deploy
// Stability: development
export let cicd_pipeline_task_type_deploy = CICD_PIPELINE_TASK_TYPE_KEY.string("deploy")

// Enum values for cicd.worker.state
// The worker is not performing work for the CICD system. It is available to the
// CICD system to perform work on (online / idle).
// Stability: development
export let cicd_worker_state_available = CICD_WORKER_STATE_KEY.string("available")
// The worker is performing work for the CICD system.
// Stability: development
export let cicd_worker_state_busy = CICD_WORKER_STATE_KEY.string("busy")
// The worker is not available to the CICD system (disconnected / down).
// Stability: development
export let cicd_worker_state_offline = CICD_WORKER_STATE_KEY.string("offline")

// Namespace: client
// ClientAddressKey is the attribute Key conforming to the "client.address"
// semantic conventions. It represents the client address - domain name if
// available without reverse DNS lookup; otherwise, IP address or Unix domain
// socket name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "client.example.com", "10.1.2.80", "/tmp/my.sock"
// Note: When observed from the server side, and when communicating through an
// intermediary, `client.address` SHOULD represent the client address behind any
// intermediaries, for example proxies, if it's available.
export const CLIENT_ADDRESS_KEY = ("client.address" as attribute::Key)
// ClientPortKey is the attribute Key conforming to the "client.port" semantic
// conventions. It represents the client port number.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: 65123
// Note: When observed from the server side, and when communicating through an
// intermediary, `client.port` SHOULD represent the client port behind any
// intermediaries, for example proxies, if it's available.
export const CLIENT_PORT_KEY = ("client.port" as attribute::Key)

// ClientAddress returns an attribute KeyValue conforming to the "client.address"
// semantic conventions. It represents the client address - domain name if
// available without reverse DNS lookup; otherwise, IP address or Unix domain
// socket name.
export function client_address(val: string) -> attribute::KeyValue {
    return CLIENT_ADDRESS_KEY.string(val)
}

// ClientPort returns an attribute KeyValue conforming to the "client.port"
// semantic conventions. It represents the client port number.
export function client_port(val: integer) -> attribute::KeyValue {
    return CLIENT_PORT_KEY.int(val)
}

// Namespace: cloud
// CloudAccountIDKey is the attribute Key conforming to the "cloud.account.id"
// semantic conventions. It represents the cloud account ID the resource is
// assigned to.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "111111111111", "opentelemetry"
export const CLOUD_ACCOUNT_ID_KEY = ("cloud.account.id" as attribute::Key)
// CloudAvailabilityZoneKey is the attribute Key conforming to the
// "cloud.availability_zone" semantic conventions. It represents the cloud
// regions often have multiple, isolated locations known as zones to increase
// availability. Availability zone represents the zone where the resource is
// running.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "us-east-1c"
// Note: Availability zones are called "zones" on Alibaba Cloud and Google
// Cloud.
export const CLOUD_AVAILABILITY_ZONE_KEY = ("cloud.availability_zone" as attribute::Key)
// CloudPlatformKey is the attribute Key conforming to the "cloud.platform"
// semantic conventions. It represents the cloud platform in use.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: The prefix of the service SHOULD match the one specified in
// `cloud.provider`.
export const CLOUD_PLATFORM_KEY = ("cloud.platform" as attribute::Key)
// CloudProviderKey is the attribute Key conforming to the "cloud.provider"
// semantic conventions. It represents the name of the cloud provider.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const CLOUD_PROVIDER_KEY = ("cloud.provider" as attribute::Key)
// CloudRegionKey is the attribute Key conforming to the "cloud.region" semantic
// conventions. It represents the geographical region within a cloud provider.
// When associated with a resource, this attribute specifies the region where
// the resource operates. When calling services or APIs deployed on a cloud,
// this attribute identifies the region where the called destination is
// deployed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "us-central1", "us-east-1"
// Note: Refer to your provider's docs to see the available regions, for example
// [Alibaba Cloud regions], [AWS regions], [Azure regions],
// [Google Cloud regions], or [Tencent Cloud regions].
//
// [Alibaba Cloud regions]: https://www.alibabacloud.com/help/doc-detail/40654.htm
// [AWS regions]: https://aws.amazon.com/about-aws/global-infrastructure/regions_az/
// [Azure regions]: https://azure.microsoft.com/global-infrastructure/geographies/
// [Google Cloud regions]: https://cloud.google.com/about/locations
// [Tencent Cloud regions]: https://www.tencentcloud.com/document/product/213/6091
export const CLOUD_REGION_KEY = ("cloud.region" as attribute::Key)
// CloudResourceIDKey is the attribute Key conforming to the "cloud.resource_id"
// semantic conventions. It represents the cloud provider-specific native
// identifier of the monitored cloud resource (e.g. an [ARN] on AWS, a
// [fully qualified resource ID] on Azure, a [full resource name] on GCP).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "arn:aws:lambda:REGION:ACCOUNT_ID:function:my-function",
// "//run.googleapis.com/projects/PROJECT_ID/locations/LOCATION_ID/services/SERVICE_ID",
// "/subscriptions/<SUBSCRIPTION_GUID>/resourceGroups/<RG>
// /providers/Microsoft.Web/sites/<FUNCAPP>/functions/<FUNC>"
// Note: On some cloud providers, it may not be possible to determine the full
// ID at startup,
// so it may be necessary to set `cloud.resource_id` as a span attribute
// instead.
//
// The exact value to use for `cloud.resource_id` depends on the cloud provider.
// The following well-known definitions MUST be used if you set this attribute
// and they apply:
//
//   - **AWS Lambda:** The function [ARN].
//     Take care not to use the "invoked ARN" directly but replace any
//     [alias suffix]
//     with the resolved function version, as the same runtime instance may be
//     invocable with
//     multiple different aliases.
//   - **GCP:** The [URI of the resource]
//   - **Azure:** The [Fully Qualified Resource ID] of the invoked function,
//     *not* the function app, having the form
//
//     `/subscriptions/<SUBSCRIPTION_GUID>/resourceGroups/<RG>/providers/Microsoft.Web/sites/<FUNCAPP>/functions/<FUNC>`
//     .
//     This means that a span attribute MUST be used, as an Azure function app
//     can host multiple functions that would usually share
//     a TracerProvider.
//
//
// [ARN]: https://docs.aws.amazon.com/general/latest/gr/aws-arns-and-namespaces.html
// [fully qualified resource ID]: https://learn.microsoft.com/rest/api/resources/resources/get-by-id
// [full resource name]: https://google.aip.dev/122#full-resource-names
// [ARN]: https://docs.aws.amazon.com/general/latest/gr/aws-arns-and-namespaces.html
// [alias suffix]: https://docs.aws.amazon.com/lambda/latest/dg/configuration-aliases.html
// [URI of the resource]: https://cloud.google.com/iam/docs/full-resource-names
// [Fully Qualified Resource ID]: https://learn.microsoft.com/rest/api/resources/resources/get-by-id
export const CLOUD_RESOURCE_ID_KEY = ("cloud.resource_id" as attribute::Key)

// CloudAccountID returns an attribute KeyValue conforming to the
// "cloud.account.id" semantic conventions. It represents the cloud account ID
// the resource is assigned to.
export function cloud_account_id(val: string) -> attribute::KeyValue {
    return CLOUD_ACCOUNT_ID_KEY.string(val)
}

// CloudAvailabilityZone returns an attribute KeyValue conforming to the
// "cloud.availability_zone" semantic conventions. It represents the cloud
// regions often have multiple, isolated locations known as zones to increase
// availability. Availability zone represents the zone where the resource is
// running.
export function cloud_availability_zone(val: string) -> attribute::KeyValue {
    return CLOUD_AVAILABILITY_ZONE_KEY.string(val)
}

// CloudRegion returns an attribute KeyValue conforming to the "cloud.region"
// semantic conventions. It represents the geographical region within a cloud
// provider. When associated with a resource, this attribute specifies the region
// where the resource operates. When calling services or APIs deployed on a
// cloud, this attribute identifies the region where the called destination is
// deployed.
export function cloud_region(val: string) -> attribute::KeyValue {
    return CLOUD_REGION_KEY.string(val)
}

// CloudResourceID returns an attribute KeyValue conforming to the
// "cloud.resource_id" semantic conventions. It represents the cloud
// provider-specific native identifier of the monitored cloud resource (e.g. an
// [ARN] on AWS, a [fully qualified resource ID] on Azure, a [full resource name]
//
//	on GCP).
//
// [ARN]: https://docs.aws.amazon.com/general/latest/gr/aws-arns-and-namespaces.html
// [fully qualified resource ID]: https://learn.microsoft.com/rest/api/resources/resources/get-by-id
// [full resource name]: https://google.aip.dev/122#full-resource-names
export function cloud_resource_id(val: string) -> attribute::KeyValue {
    return CLOUD_RESOURCE_ID_KEY.string(val)
}

// Enum values for cloud.platform
// Alibaba Cloud Elastic Compute Service
// Stability: development
export let cloud_platform_alibaba_cloud_ecs = CLOUD_PLATFORM_KEY.string("alibaba_cloud_ecs")
// Alibaba Cloud Function Compute
// Stability: development
export let cloud_platform_alibaba_cloud_fc = CLOUD_PLATFORM_KEY.string("alibaba_cloud_fc")
// Red Hat OpenShift on Alibaba Cloud
// Stability: development
export let cloud_platform_alibaba_cloud_open_shift = CLOUD_PLATFORM_KEY.string("alibaba_cloud_openshift")
// AWS Elastic Compute Cloud
// Stability: development
export let cloud_platform_awsec2 = CLOUD_PLATFORM_KEY.string("aws_ec2")
// AWS Elastic Container Service
// Stability: development
export let cloud_platform_awsecs = CLOUD_PLATFORM_KEY.string("aws_ecs")
// AWS Elastic Kubernetes Service
// Stability: development
export let cloud_platform_awseks = CLOUD_PLATFORM_KEY.string("aws_eks")
// AWS Lambda
// Stability: development
export let cloud_platform_aws_lambda = CLOUD_PLATFORM_KEY.string("aws_lambda")
// AWS Elastic Beanstalk
// Stability: development
export let cloud_platform_aws_elastic_beanstalk = CLOUD_PLATFORM_KEY.string("aws_elastic_beanstalk")
// AWS App Runner
// Stability: development
export let cloud_platform_aws_app_runner = CLOUD_PLATFORM_KEY.string("aws_app_runner")
// Red Hat OpenShift on AWS (ROSA)
// Stability: development
export let cloud_platform_aws_open_shift = CLOUD_PLATFORM_KEY.string("aws_openshift")
// Azure Virtual Machines
// Stability: development
export let cloud_platform_azure_vm = CLOUD_PLATFORM_KEY.string("azure.vm")
// Azure Container Apps
// Stability: development
export let cloud_platform_azure_container_apps = CLOUD_PLATFORM_KEY.string("azure.container_apps")
// Azure Container Instances
// Stability: development
export let cloud_platform_azure_container_instances = CLOUD_PLATFORM_KEY.string("azure.container_instances")
// Azure Kubernetes Service
// Stability: development
export let cloud_platform_azure_aks = CLOUD_PLATFORM_KEY.string("azure.aks")
// Azure Functions
// Stability: development
export let cloud_platform_azure_functions = CLOUD_PLATFORM_KEY.string("azure.functions")
// Azure App Service
// Stability: development
export let cloud_platform_azure_app_service = CLOUD_PLATFORM_KEY.string("azure.app_service")
// Azure Red Hat OpenShift
// Stability: development
export let cloud_platform_azure_open_shift = CLOUD_PLATFORM_KEY.string("azure.openshift")
// Google Bare Metal Solution (BMS)
// Stability: development
export let cloud_platform_gcp_bare_metal_solution = CLOUD_PLATFORM_KEY.string("gcp_bare_metal_solution")
// Google Cloud Compute Engine (GCE)
// Stability: development
export let cloud_platform_gcp_compute_engine = CLOUD_PLATFORM_KEY.string("gcp_compute_engine")
// Google Cloud Run
// Stability: development
export let cloud_platform_gcp_cloud_run = CLOUD_PLATFORM_KEY.string("gcp_cloud_run")
// Google Cloud Kubernetes Engine (GKE)
// Stability: development
export let cloud_platform_gcp_kubernetes_engine = CLOUD_PLATFORM_KEY.string("gcp_kubernetes_engine")
// Google Cloud Functions (GCF)
// Stability: development
export let cloud_platform_gcp_cloud_functions = CLOUD_PLATFORM_KEY.string("gcp_cloud_functions")
// Google Cloud App Engine (GAE)
// Stability: development
export let cloud_platform_gcp_app_engine = CLOUD_PLATFORM_KEY.string("gcp_app_engine")
// Red Hat OpenShift on Google Cloud
// Stability: development
export let cloud_platform_gcp_open_shift = CLOUD_PLATFORM_KEY.string("gcp_openshift")
// Red Hat OpenShift on IBM Cloud
// Stability: development
export let cloud_platform_ibm_cloud_open_shift = CLOUD_PLATFORM_KEY.string("ibm_cloud_openshift")
// Compute on Oracle Cloud Infrastructure (OCI)
// Stability: development
export let cloud_platform_oracle_cloud_compute = CLOUD_PLATFORM_KEY.string("oracle_cloud_compute")
// Kubernetes Engine (OKE) on Oracle Cloud Infrastructure (OCI)
// Stability: development
export let cloud_platform_oracle_cloud_oke = CLOUD_PLATFORM_KEY.string("oracle_cloud_oke")
// Tencent Cloud Cloud Virtual Machine (CVM)
// Stability: development
export let cloud_platform_tencent_cloud_cvm = CLOUD_PLATFORM_KEY.string("tencent_cloud_cvm")
// Tencent Cloud Elastic Kubernetes Service (EKS)
// Stability: development
export let cloud_platform_tencent_cloud_eks = CLOUD_PLATFORM_KEY.string("tencent_cloud_eks")
// Tencent Cloud Serverless Cloud Function (SCF)
// Stability: development
export let cloud_platform_tencent_cloud_scf = CLOUD_PLATFORM_KEY.string("tencent_cloud_scf")

// Enum values for cloud.provider
// Alibaba Cloud
// Stability: development
export let cloud_provider_alibaba_cloud = CLOUD_PROVIDER_KEY.string("alibaba_cloud")
// Amazon Web Services
// Stability: development
export let cloud_provider_aws = CLOUD_PROVIDER_KEY.string("aws")
// Microsoft Azure
// Stability: development
export let cloud_provider_azure = CLOUD_PROVIDER_KEY.string("azure")
// Google Cloud Platform
// Stability: development
export let cloud_provider_gcp = CLOUD_PROVIDER_KEY.string("gcp")
// Heroku Platform as a Service
// Stability: development
export let cloud_provider_heroku = CLOUD_PROVIDER_KEY.string("heroku")
// IBM Cloud
// Stability: development
export let cloud_provider_ibm_cloud = CLOUD_PROVIDER_KEY.string("ibm_cloud")
// Oracle Cloud Infrastructure (OCI)
// Stability: development
export let cloud_provider_oracle_cloud = CLOUD_PROVIDER_KEY.string("oracle_cloud")
// Tencent Cloud
// Stability: development
export let cloud_provider_tencent_cloud = CLOUD_PROVIDER_KEY.string("tencent_cloud")

// Namespace: cloudevents
// CloudEventsEventIDKey is the attribute Key conforming to the
// "cloudevents.event_id" semantic conventions. It represents the [event_id]
// uniquely identifies the event.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "123e4567-e89b-12d3-a456-426614174000", "0001"
//
// [event_id]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#id
export const CLOUD_EVENTS_EVENT_ID_KEY = ("cloudevents.event_id" as attribute::Key)
// CloudEventsEventSourceKey is the attribute Key conforming to the
// "cloudevents.event_source" semantic conventions. It represents the [source]
// identifies the context in which an event happened.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "https://github.com/cloudevents", "/cloudevents/spec/pull/123",
// "my-service"
//
// [source]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#source-1
export const CLOUD_EVENTS_EVENT_SOURCE_KEY = ("cloudevents.event_source" as attribute::Key)
// CloudEventsEventSpecVersionKey is the attribute Key conforming to the
// "cloudevents.event_spec_version" semantic conventions. It represents the
// [version of the CloudEvents specification] which the event uses.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0
//
// [version of the CloudEvents specification]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#specversion
export const CLOUD_EVENTS_EVENT_SPEC_VERSION_KEY = ("cloudevents.event_spec_version" as attribute::Key)
// CloudEventsEventSubjectKey is the attribute Key conforming to the
// "cloudevents.event_subject" semantic conventions. It represents the [subject]
//  of the event in the context of the event producer (identified by source).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: mynewfile.jpg
//
// [subject]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#subject
export const CLOUD_EVENTS_EVENT_SUBJECT_KEY = ("cloudevents.event_subject" as attribute::Key)
// CloudEventsEventTypeKey is the attribute Key conforming to the
// "cloudevents.event_type" semantic conventions. It represents the [event_type]
//  contains a value describing the type of event related to the originating
// occurrence.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "com.github.pull_request.opened", "com.example.object.deleted.v2"
//
// [event_type]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#type
export const CLOUD_EVENTS_EVENT_TYPE_KEY = ("cloudevents.event_type" as attribute::Key)

// CloudEventsEventID returns an attribute KeyValue conforming to the
// "cloudevents.event_id" semantic conventions. It represents the [event_id]
// uniquely identifies the event.
//
// [event_id]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#id
export function cloud_events_event_id(val: string) -> attribute::KeyValue {
    return CLOUD_EVENTS_EVENT_ID_KEY.string(val)
}

// CloudEventsEventSource returns an attribute KeyValue conforming to the
// "cloudevents.event_source" semantic conventions. It represents the [source]
// identifies the context in which an event happened.
//
// [source]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#source-1
export function cloud_events_event_source(val: string) -> attribute::KeyValue {
    return CLOUD_EVENTS_EVENT_SOURCE_KEY.string(val)
}

// CloudEventsEventSpecVersion returns an attribute KeyValue conforming to the
// "cloudevents.event_spec_version" semantic conventions. It represents the
// [version of the CloudEvents specification] which the event uses.
//
// [version of the CloudEvents specification]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#specversion
export function cloud_events_event_spec_version(val: string) -> attribute::KeyValue {
    return CLOUD_EVENTS_EVENT_SPEC_VERSION_KEY.string(val)
}

// CloudEventsEventSubject returns an attribute KeyValue conforming to the
// "cloudevents.event_subject" semantic conventions. It represents the [subject]
// of the event in the context of the event producer (identified by source).
//
// [subject]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#subject
export function cloud_events_event_subject(val: string) -> attribute::KeyValue {
    return CLOUD_EVENTS_EVENT_SUBJECT_KEY.string(val)
}

// CloudEventsEventType returns an attribute KeyValue conforming to the
// "cloudevents.event_type" semantic conventions. It represents the [event_type]
// contains a value describing the type of event related to the originating
// occurrence.
//
// [event_type]: https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md#type
export function cloud_events_event_type(val: string) -> attribute::KeyValue {
    return CLOUD_EVENTS_EVENT_TYPE_KEY.string(val)
}

// Namespace: cloudfoundry
// CloudFoundryAppIDKey is the attribute Key conforming to the
// "cloudfoundry.app.id" semantic conventions. It represents the guid of the
// application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "218fc5a9-a5f1-4b54-aa05-46717d0ab26d"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.application_id`. This is the same value as
// reported by `cf app <app-name> --guid`.
export const CLOUD_FOUNDRY_APP_ID_KEY = ("cloudfoundry.app.id" as attribute::Key)
// CloudFoundryAppInstanceIDKey is the attribute Key conforming to the
// "cloudfoundry.app.instance.id" semantic conventions. It represents the index
// of the application instance. 0 when just one instance is active.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0", "1"
// Note: CloudFoundry defines the `instance_id` in the [Loggregator v2 envelope]
// .
// It is used for logs and metrics emitted by CloudFoundry. It is
// supposed to contain the application instance index for applications
// deployed on the runtime.
//
// Application instrumentation should use the value from environment
// variable `CF_INSTANCE_INDEX`.
//
// [Loggregator v2 envelope]: https://github.com/cloudfoundry/loggregator-api#v2-envelope
export const CLOUD_FOUNDRY_APP_INSTANCE_ID_KEY = ("cloudfoundry.app.instance.id" as attribute::Key)
// CloudFoundryAppNameKey is the attribute Key conforming to the
// "cloudfoundry.app.name" semantic conventions. It represents the name of the
// application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-app-name"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.application_name`. This is the same value
// as reported by `cf apps`.
export const CLOUD_FOUNDRY_APP_NAME_KEY = ("cloudfoundry.app.name" as attribute::Key)
// CloudFoundryOrgIDKey is the attribute Key conforming to the
// "cloudfoundry.org.id" semantic conventions. It represents the guid of the
// CloudFoundry org the application is running in.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "218fc5a9-a5f1-4b54-aa05-46717d0ab26d"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.org_id`. This is the same value as
// reported by `cf org <org-name> --guid`.
export const CLOUD_FOUNDRY_ORG_ID_KEY = ("cloudfoundry.org.id" as attribute::Key)
// CloudFoundryOrgNameKey is the attribute Key conforming to the
// "cloudfoundry.org.name" semantic conventions. It represents the name of the
// CloudFoundry organization the app is running in.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-org-name"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.org_name`. This is the same value as
// reported by `cf orgs`.
export const CLOUD_FOUNDRY_ORG_NAME_KEY = ("cloudfoundry.org.name" as attribute::Key)
// CloudFoundryProcessIDKey is the attribute Key conforming to the
// "cloudfoundry.process.id" semantic conventions. It represents the UID
// identifying the process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "218fc5a9-a5f1-4b54-aa05-46717d0ab26d"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.process_id`. It is supposed to be equal to
// `VCAP_APPLICATION.app_id` for applications deployed to the runtime.
// For system components, this could be the actual PID.
export const CLOUD_FOUNDRY_PROCESS_ID_KEY = ("cloudfoundry.process.id" as attribute::Key)
// CloudFoundryProcessTypeKey is the attribute Key conforming to the
// "cloudfoundry.process.type" semantic conventions. It represents the type of
// process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "web"
// Note: CloudFoundry applications can consist of multiple jobs. Usually the
// main process will be of type `web`. There can be additional background
// tasks or side-cars with different process types.
export const CLOUD_FOUNDRY_PROCESS_TYPE_KEY = ("cloudfoundry.process.type" as attribute::Key)
// CloudFoundrySpaceIDKey is the attribute Key conforming to the
// "cloudfoundry.space.id" semantic conventions. It represents the guid of the
// CloudFoundry space the application is running in.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "218fc5a9-a5f1-4b54-aa05-46717d0ab26d"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.space_id`. This is the same value as
// reported by `cf space <space-name> --guid`.
export const CLOUD_FOUNDRY_SPACE_ID_KEY = ("cloudfoundry.space.id" as attribute::Key)
// CloudFoundrySpaceNameKey is the attribute Key conforming to the
// "cloudfoundry.space.name" semantic conventions. It represents the name of the
// CloudFoundry space the application is running in.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-space-name"
// Note: Application instrumentation should use the value from environment
// variable `VCAP_APPLICATION.space_name`. This is the same value as
// reported by `cf spaces`.
export const CLOUD_FOUNDRY_SPACE_NAME_KEY = ("cloudfoundry.space.name" as attribute::Key)
// CloudFoundrySystemIDKey is the attribute Key conforming to the
// "cloudfoundry.system.id" semantic conventions. It represents a guid or
// another name describing the event source.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "cf/gorouter"
// Note: CloudFoundry defines the `source_id` in the [Loggregator v2 envelope].
// It is used for logs and metrics emitted by CloudFoundry. It is
// supposed to contain the component name, e.g. "gorouter", for
// CloudFoundry components.
//
// When system components are instrumented, values from the
// [Bosh spec]
// should be used. The `system.id` should be set to
// `spec.deployment/spec.name`.
//
// [Loggregator v2 envelope]: https://github.com/cloudfoundry/loggregator-api#v2-envelope
// [Bosh spec]: https://bosh.io/docs/jobs/#properties-spec
export const CLOUD_FOUNDRY_SYSTEM_ID_KEY = ("cloudfoundry.system.id" as attribute::Key)
// CloudFoundrySystemInstanceIDKey is the attribute Key conforming to the
// "cloudfoundry.system.instance.id" semantic conventions. It represents a guid
// describing the concrete instance of the event source.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "218fc5a9-a5f1-4b54-aa05-46717d0ab26d"
// Note: CloudFoundry defines the `instance_id` in the [Loggregator v2 envelope]
// .
// It is used for logs and metrics emitted by CloudFoundry. It is
// supposed to contain the vm id for CloudFoundry components.
//
// When system components are instrumented, values from the
// [Bosh spec]
// should be used. The `system.instance.id` should be set to `spec.id`.
//
// [Loggregator v2 envelope]: https://github.com/cloudfoundry/loggregator-api#v2-envelope
// [Bosh spec]: https://bosh.io/docs/jobs/#properties-spec
export const CLOUD_FOUNDRY_SYSTEM_INSTANCE_ID_KEY = ("cloudfoundry.system.instance.id" as attribute::Key)

// CloudFoundryAppID returns an attribute KeyValue conforming to the
// "cloudfoundry.app.id" semantic conventions. It represents the guid of the
// application.
export function cloud_foundry_app_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_APP_ID_KEY.string(val)
}

// CloudFoundryAppInstanceID returns an attribute KeyValue conforming to the
// "cloudfoundry.app.instance.id" semantic conventions. It represents the index
// of the application instance. 0 when just one instance is active.
export function cloud_foundry_app_instance_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_APP_INSTANCE_ID_KEY.string(val)
}

// CloudFoundryAppName returns an attribute KeyValue conforming to the
// "cloudfoundry.app.name" semantic conventions. It represents the name of the
// application.
export function cloud_foundry_app_name(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_APP_NAME_KEY.string(val)
}

// CloudFoundryOrgID returns an attribute KeyValue conforming to the
// "cloudfoundry.org.id" semantic conventions. It represents the guid of the
// CloudFoundry org the application is running in.
export function cloud_foundry_org_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_ORG_ID_KEY.string(val)
}

// CloudFoundryOrgName returns an attribute KeyValue conforming to the
// "cloudfoundry.org.name" semantic conventions. It represents the name of the
// CloudFoundry organization the app is running in.
export function cloud_foundry_org_name(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_ORG_NAME_KEY.string(val)
}

// CloudFoundryProcessID returns an attribute KeyValue conforming to the
// "cloudfoundry.process.id" semantic conventions. It represents the UID
// identifying the process.
export function cloud_foundry_process_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_PROCESS_ID_KEY.string(val)
}

// CloudFoundryProcessType returns an attribute KeyValue conforming to the
// "cloudfoundry.process.type" semantic conventions. It represents the type of
// process.
export function cloud_foundry_process_type(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_PROCESS_TYPE_KEY.string(val)
}

// CloudFoundrySpaceID returns an attribute KeyValue conforming to the
// "cloudfoundry.space.id" semantic conventions. It represents the guid of the
// CloudFoundry space the application is running in.
export function cloud_foundry_space_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_SPACE_ID_KEY.string(val)
}

// CloudFoundrySpaceName returns an attribute KeyValue conforming to the
// "cloudfoundry.space.name" semantic conventions. It represents the name of the
// CloudFoundry space the application is running in.
export function cloud_foundry_space_name(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_SPACE_NAME_KEY.string(val)
}

// CloudFoundrySystemID returns an attribute KeyValue conforming to the
// "cloudfoundry.system.id" semantic conventions. It represents a guid or another
// name describing the event source.
export function cloud_foundry_system_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_SYSTEM_ID_KEY.string(val)
}

// CloudFoundrySystemInstanceID returns an attribute KeyValue conforming to the
// "cloudfoundry.system.instance.id" semantic conventions. It represents a guid
// describing the concrete instance of the event source.
export function cloud_foundry_system_instance_id(val: string) -> attribute::KeyValue {
    return CLOUD_FOUNDRY_SYSTEM_INSTANCE_ID_KEY.string(val)
}

// Namespace: code
// CodeColumnNumberKey is the attribute Key conforming to the
// "code.column.number" semantic conventions. It represents the column number in
// `code.file.path` best representing the operation. It SHOULD point within the
// code unit named in `code.function.name`. This attribute MUST NOT be used on
// the Profile signal since the data is already captured in 'message Line'. This
// constraint is imposed to prevent redundancy and maintain data integrity.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
export const CODE_COLUMN_NUMBER_KEY = ("code.column.number" as attribute::Key)
// CodeFilePathKey is the attribute Key conforming to the "code.file.path"
// semantic conventions. It represents the source code file name that identifies
// the code unit as uniquely as possible (preferably an absolute file path).
// This attribute MUST NOT be used on the Profile signal since the data is
// already captured in 'message Function'. This constraint is imposed to prevent
// redundancy and maintain data integrity.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: /usr/local/MyApplication/content_root/app/index.php
export const CODE_FILE_PATH_KEY = ("code.file.path" as attribute::Key)
// CodeFunctionNameKey is the attribute Key conforming to the
// "code.function.name" semantic conventions. It represents the method or
// function fully-qualified name without arguments. The value should fit the
// natural representation of the language runtime, which is also likely the same
// used within `code.stacktrace` attribute value. This attribute MUST NOT be
// used on the Profile signal since the data is already captured in 'message
// Function'. This constraint is imposed to prevent redundancy and maintain data
// integrity.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "com.example.MyHttpService.serveRequest",
// "GuzzleHttp\Client::transfer", "fopen"
// Note: Values and format depends on each language runtime, thus it is
// impossible to provide an exhaustive list of examples.
// The values are usually the same (or prefixes of) the ones found in native
// stack trace representation stored in
// `code.stacktrace` without information on arguments.
//
// Examples:
//
//   - Java method: `com.example.MyHttpService.serveRequest`
//   - Java anonymous class method: `com.mycompany.Main$1.myMethod`
//   - Java lambda method:
//     `com.mycompany.Main$$Lambda/0x0000748ae4149c00.myMethod`
//   - PHP function: `GuzzleHttp\Client::transfer`
//   - Go function: `github.com/my/repo/pkg.foo.func5`
//   - Elixir: `OpenTelemetry.Ctx.new`
//   - Erlang: `opentelemetry_ctx:new`
//   - Rust: `playground::my_module::my_cool_func`
//   - C function: `fopen`
export const CODE_FUNCTION_NAME_KEY = ("code.function.name" as attribute::Key)
// CodeLineNumberKey is the attribute Key conforming to the "code.line.number"
// semantic conventions. It represents the line number in `code.file.path` best
// representing the operation. It SHOULD point within the code unit named in
// `code.function.name`. This attribute MUST NOT be used on the Profile signal
// since the data is already captured in 'message Line'. This constraint is
// imposed to prevent redundancy and maintain data integrity.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
export const CODE_LINE_NUMBER_KEY = ("code.line.number" as attribute::Key)
// CodeStacktraceKey is the attribute Key conforming to the "code.stacktrace"
// semantic conventions. It represents a stacktrace as a string in the natural
// representation for the language runtime. The representation is identical to
// [`exception.stacktrace`]. This attribute MUST NOT be used on the Profile
// signal since the data is already captured in 'message Location'. This
// constraint is imposed to prevent redundancy and maintain data integrity.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: at com.example.GenerateTrace.methodB(GenerateTrace.java:13)\n at
// com.example.GenerateTrace.methodA(GenerateTrace.java:9)\n at
// com.example.GenerateTrace.main(GenerateTrace.java:5)
//
// [`exception.stacktrace`]: /docs/exceptions/exceptions-spans.md#stacktrace-representation
export const CODE_STACKTRACE_KEY = ("code.stacktrace" as attribute::Key)

// CodeColumnNumber returns an attribute KeyValue conforming to the
// "code.column.number" semantic conventions. It represents the column number in
// `code.file.path` best representing the operation. It SHOULD point within the
// code unit named in `code.function.name`. This attribute MUST NOT be used on
// the Profile signal since the data is already captured in 'message Line'. This
// constraint is imposed to prevent redundancy and maintain data integrity.
export function code_column_number(val: integer) -> attribute::KeyValue {
    return CODE_COLUMN_NUMBER_KEY.int(val)
}

// CodeFilePath returns an attribute KeyValue conforming to the "code.file.path"
// semantic conventions. It represents the source code file name that identifies
// the code unit as uniquely as possible (preferably an absolute file path). This
// attribute MUST NOT be used on the Profile signal since the data is already
// captured in 'message Function'. This constraint is imposed to prevent
// redundancy and maintain data integrity.
export function code_file_path(val: string) -> attribute::KeyValue {
    return CODE_FILE_PATH_KEY.string(val)
}

// CodeFunctionName returns an attribute KeyValue conforming to the
// "code.function.name" semantic conventions. It represents the method or
// function fully-qualified name without arguments. The value should fit the
// natural representation of the language runtime, which is also likely the same
// used within `code.stacktrace` attribute value. This attribute MUST NOT be used
// on the Profile signal since the data is already captured in 'message
// Function'. This constraint is imposed to prevent redundancy and maintain data
// integrity.
export function code_function_name(val: string) -> attribute::KeyValue {
    return CODE_FUNCTION_NAME_KEY.string(val)
}

// CodeLineNumber returns an attribute KeyValue conforming to the
// "code.line.number" semantic conventions. It represents the line number in
// `code.file.path` best representing the operation. It SHOULD point within the
// code unit named in `code.function.name`. This attribute MUST NOT be used on
// the Profile signal since the data is already captured in 'message Line'. This
// constraint is imposed to prevent redundancy and maintain data integrity.
export function code_line_number(val: integer) -> attribute::KeyValue {
    return CODE_LINE_NUMBER_KEY.int(val)
}

// CodeStacktrace returns an attribute KeyValue conforming to the
// "code.stacktrace" semantic conventions. It represents a stacktrace as a string
// in the natural representation for the language runtime. The representation is
// identical to [`exception.stacktrace`]. This attribute MUST NOT be used on the
// Profile signal since the data is already captured in 'message Location'. This
// constraint is imposed to prevent redundancy and maintain data integrity.
//
// [`exception.stacktrace`]: /docs/exceptions/exceptions-spans.md#stacktrace-representation
export function code_stacktrace(val: string) -> attribute::KeyValue {
    return CODE_STACKTRACE_KEY.string(val)
}

// Namespace: container
// ContainerCommandKey is the attribute Key conforming to the
// "container.command" semantic conventions. It represents the command used to
// run the container (i.e. the command name).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "otelcontribcol"
// Note: If using embedded credentials or sensitive data, it is recommended to
// remove them to prevent potential leakage.
export const CONTAINER_COMMAND_KEY = ("container.command" as attribute::Key)
// ContainerCommandArgsKey is the attribute Key conforming to the
// "container.command_args" semantic conventions. It represents the all the
// command arguments (including the command/executable itself) run by the
// container.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "otelcontribcol", "--config", "config.yaml"
export const CONTAINER_COMMAND_ARGS_KEY = ("container.command_args" as attribute::Key)
// ContainerCommandLineKey is the attribute Key conforming to the
// "container.command_line" semantic conventions. It represents the full command
// run by the container as a single string representing the full command.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "otelcontribcol --config config.yaml"
export const CONTAINER_COMMAND_LINE_KEY = ("container.command_line" as attribute::Key)
// ContainerCSIPluginNameKey is the attribute Key conforming to the
// "container.csi.plugin.name" semantic conventions. It represents the name of
// the CSI ([Container Storage Interface]) plugin used by the volume.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "pd.csi.storage.gke.io"
// Note: This can sometimes be referred to as a "driver" in CSI implementations.
// This should represent the `name` field of the GetPluginInfo RPC.
//
// [Container Storage Interface]: https://github.com/container-storage-interface/spec
export const CONTAINER_CSI_PLUGIN_NAME_KEY = ("container.csi.plugin.name" as attribute::Key)
// ContainerCSIVolumeIDKey is the attribute Key conforming to the
// "container.csi.volume.id" semantic conventions. It represents the unique
// volume ID returned by the CSI ([Container Storage Interface]) plugin.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "projects/my-gcp-project/zones/my-gcp-zone/disks/my-gcp-disk"
// Note: This can sometimes be referred to as a "volume handle" in CSI
// implementations. This should represent the `Volume.volume_id` field in CSI
// spec.
//
// [Container Storage Interface]: https://github.com/container-storage-interface/spec
export const CONTAINER_CSI_VOLUME_ID_KEY = ("container.csi.volume.id" as attribute::Key)
// ContainerIDKey is the attribute Key conforming to the "container.id" semantic
// conventions. It represents the container ID. Usually a UUID, as for example
// used to [identify Docker containers]. The UUID might be abbreviated.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "a3bf90e006b2"
//
// [identify Docker containers]: https://docs.docker.com/engine/containers/run/#container-identification
export const CONTAINER_ID_KEY = ("container.id" as attribute::Key)
// ContainerImageIDKey is the attribute Key conforming to the
// "container.image.id" semantic conventions. It represents the runtime specific
// image identifier. Usually a hash algorithm followed by a UUID.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "sha256:19c92d0a00d1b66d897bceaa7319bee0dd38a10a851c60bcec9474aa3f01e50f"
// Note: Docker defines a sha256 of the image id; `container.image.id`
// corresponds to the `Image` field from the Docker container inspect [API]
// endpoint.
// K8s defines a link to the container registry repository with digest
// `"imageID": "registry.azurecr.io /namespace/service/dockerfile@sha256:bdeabd40c3a8a492eaf9e8e44d0ebbb84bac7ee25ac0cf8a7159d25f62555625"`
// .
// The ID is assigned by the container runtime and can vary in different
// environments. Consider using `oci.manifest.digest` if it is important to
// identify the same image in different environments/runtimes.
//
// [API]: https://docs.docker.com/engine/api/v1.43/#tag/Container/operation/ContainerInspect
export const CONTAINER_IMAGE_ID_KEY = ("container.image.id" as attribute::Key)
// ContainerImageNameKey is the attribute Key conforming to the
// "container.image.name" semantic conventions. It represents the name of the
// image the container was built on.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "gcr.io/opentelemetry/operator"
export const CONTAINER_IMAGE_NAME_KEY = ("container.image.name" as attribute::Key)
// ContainerImageRepoDigestsKey is the attribute Key conforming to the
// "container.image.repo_digests" semantic conventions. It represents the repo
// digests of the container image as provided by the container runtime.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "example@sha256:afcc7f1ac1b49db317a7196c902e61c6c3c4607d63599ee1a82d702d249a0ccb",
// "internal.registry.example.com:5000/example@sha256:b69959407d21e8a062e0416bf13405bb2b71ed7a84dde4158ebafacfa06f5578"
// Note: [Docker] and [CRI] report those under the `RepoDigests` field.
//
// [Docker]: https://docs.docker.com/engine/api/v1.43/#tag/Image/operation/ImageInspect
// [CRI]: https://github.com/kubernetes/cri-api/blob/c75ef5b473bbe2d0a4fc92f82235efd665ea8e9f/pkg/apis/runtime/v1/api.proto#L1237-L1238
export const CONTAINER_IMAGE_REPO_DIGESTS_KEY = ("container.image.repo_digests" as attribute::Key)
// ContainerImageTagsKey is the attribute Key conforming to the
// "container.image.tags" semantic conventions. It represents the container
// image tags. An example can be found in [Docker Image Inspect]. Should be only
// the `<tag>` section of the full name for example from
// `registry.example.com/my-org/my-image:<tag>`.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "v1.27.1", "3.5.7-0"
//
// [Docker Image Inspect]: https://docs.docker.com/engine/api/v1.43/#tag/Image/operation/ImageInspect
export const CONTAINER_IMAGE_TAGS_KEY = ("container.image.tags" as attribute::Key)
// ContainerNameKey is the attribute Key conforming to the "container.name"
// semantic conventions. It represents the container name used by container
// runtime.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry-autoconf"
export const CONTAINER_NAME_KEY = ("container.name" as attribute::Key)
// ContainerRuntimeDescriptionKey is the attribute Key conforming to the
// "container.runtime.description" semantic conventions. It represents a
// description about the runtime which could include, for example details about
// the CRI/API version being used or other customisations.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "docker://19.3.1 - CRI: 1.22.0"
export const CONTAINER_RUNTIME_DESCRIPTION_KEY = ("container.runtime.description" as attribute::Key)
// ContainerRuntimeNameKey is the attribute Key conforming to the
// "container.runtime.name" semantic conventions. It represents the container
// runtime managing this container.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "docker", "containerd", "rkt"
export const CONTAINER_RUNTIME_NAME_KEY = ("container.runtime.name" as attribute::Key)
// ContainerRuntimeVersionKey is the attribute Key conforming to the
// "container.runtime.version" semantic conventions. It represents the version
// of the runtime of this process, as returned by the runtime without
// modification.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0.0
export const CONTAINER_RUNTIME_VERSION_KEY = ("container.runtime.version" as attribute::Key)

// ContainerCommand returns an attribute KeyValue conforming to the
// "container.command" semantic conventions. It represents the command used to
// run the container (i.e. the command name).
export function container_command(val: string) -> attribute::KeyValue {
    return CONTAINER_COMMAND_KEY.string(val)
}

// ContainerCommandArgs returns an attribute KeyValue conforming to the
// "container.command_args" semantic conventions. It represents the all the
// command arguments (including the command/executable itself) run by the
// container.
export function container_command_args(val: [string]...) -> attribute::KeyValue {
    return CONTAINER_COMMAND_ARGS_KEY.string_slice(val)
}

// ContainerCommandLine returns an attribute KeyValue conforming to the
// "container.command_line" semantic conventions. It represents the full command
// run by the container as a single string representing the full command.
export function container_command_line(val: string) -> attribute::KeyValue {
    return CONTAINER_COMMAND_LINE_KEY.string(val)
}

// ContainerCSIPluginName returns an attribute KeyValue conforming to the
// "container.csi.plugin.name" semantic conventions. It represents the name of
// the CSI ([Container Storage Interface]) plugin used by the volume.
//
// [Container Storage Interface]: https://github.com/container-storage-interface/spec
export function container_csi_plugin_name(val: string) -> attribute::KeyValue {
    return CONTAINER_CSI_PLUGIN_NAME_KEY.string(val)
}

// ContainerCSIVolumeID returns an attribute KeyValue conforming to the
// "container.csi.volume.id" semantic conventions. It represents the unique
// volume ID returned by the CSI ([Container Storage Interface]) plugin.
//
// [Container Storage Interface]: https://github.com/container-storage-interface/spec
export function container_csi_volume_id(val: string) -> attribute::KeyValue {
    return CONTAINER_CSI_VOLUME_ID_KEY.string(val)
}

// ContainerID returns an attribute KeyValue conforming to the "container.id"
// semantic conventions. It represents the container ID. Usually a UUID, as for
// example used to [identify Docker containers]. The UUID might be abbreviated.
//
// [identify Docker containers]: https://docs.docker.com/engine/containers/run/#container-identification
export function container_id(val: string) -> attribute::KeyValue {
    return CONTAINER_ID_KEY.string(val)
}

// ContainerImageID returns an attribute KeyValue conforming to the
// "container.image.id" semantic conventions. It represents the runtime specific
// image identifier. Usually a hash algorithm followed by a UUID.
export function container_image_id(val: string) -> attribute::KeyValue {
    return CONTAINER_IMAGE_ID_KEY.string(val)
}

// ContainerImageName returns an attribute KeyValue conforming to the
// "container.image.name" semantic conventions. It represents the name of the
// image the container was built on.
export function container_image_name(val: string) -> attribute::KeyValue {
    return CONTAINER_IMAGE_NAME_KEY.string(val)
}

// ContainerImageRepoDigests returns an attribute KeyValue conforming to the
// "container.image.repo_digests" semantic conventions. It represents the repo
// digests of the container image as provided by the container runtime.
export function container_image_repo_digests(val: [string]...) -> attribute::KeyValue {
    return CONTAINER_IMAGE_REPO_DIGESTS_KEY.string_slice(val)
}

// ContainerImageTags returns an attribute KeyValue conforming to the
// "container.image.tags" semantic conventions. It represents the container image
// tags. An example can be found in [Docker Image Inspect]. Should be only the
// `<tag>` section of the full name for example from
// `registry.example.com/my-org/my-image:<tag>`.
//
// [Docker Image Inspect]: https://docs.docker.com/engine/api/v1.43/#tag/Image/operation/ImageInspect
export function container_image_tags(val: [string]...) -> attribute::KeyValue {
    return CONTAINER_IMAGE_TAGS_KEY.string_slice(val)
}

// ContainerLabel returns an attribute KeyValue conforming to the
// "container.label" semantic conventions. It represents the container labels,
// `<key>` being the label name, the value being the label value.
export function container_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("container.label." + key, val)
}

// ContainerName returns an attribute KeyValue conforming to the "container.name"
// semantic conventions. It represents the container name used by container
// runtime.
export function container_name(val: string) -> attribute::KeyValue {
    return CONTAINER_NAME_KEY.string(val)
}

// ContainerRuntimeDescription returns an attribute KeyValue conforming to the
// "container.runtime.description" semantic conventions. It represents a
// description about the runtime which could include, for example details about
// the CRI/API version being used or other customisations.
export function container_runtime_description(val: string) -> attribute::KeyValue {
    return CONTAINER_RUNTIME_DESCRIPTION_KEY.string(val)
}

// ContainerRuntimeName returns an attribute KeyValue conforming to the
// "container.runtime.name" semantic conventions. It represents the container
// runtime managing this container.
export function container_runtime_name(val: string) -> attribute::KeyValue {
    return CONTAINER_RUNTIME_NAME_KEY.string(val)
}

// ContainerRuntimeVersion returns an attribute KeyValue conforming to the
// "container.runtime.version" semantic conventions. It represents the version of
// the runtime of this process, as returned by the runtime without modification.
export function container_runtime_version(val: string) -> attribute::KeyValue {
    return CONTAINER_RUNTIME_VERSION_KEY.string(val)
}

// Namespace: cpu
// CPULogicalNumberKey is the attribute Key conforming to the
// "cpu.logical_number" semantic conventions. It represents the logical CPU
// number [0..n-1].
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1
export const CPU_LOGICAL_NUMBER_KEY = ("cpu.logical_number" as attribute::Key)
// CPUModeKey is the attribute Key conforming to the "cpu.mode" semantic
// conventions. It represents the mode of the CPU.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "user", "system"
export const CPU_MODE_KEY = ("cpu.mode" as attribute::Key)

// CPULogicalNumber returns an attribute KeyValue conforming to the
// "cpu.logical_number" semantic conventions. It represents the logical CPU
// number [0..n-1].
export function cpu_logical_number(val: integer) -> attribute::KeyValue {
    return CPU_LOGICAL_NUMBER_KEY.int(val)
}

// Enum values for cpu.mode
// User
// Stability: development
export let cpu_mode_user = CPU_MODE_KEY.string("user")
// System
// Stability: development
export let cpu_mode_system = CPU_MODE_KEY.string("system")
// Nice
// Stability: development
export let cpu_mode_nice = CPU_MODE_KEY.string("nice")
// Idle
// Stability: development
export let cpu_mode_idle = CPU_MODE_KEY.string("idle")
// IO Wait
// Stability: development
export let cpu_mode_io_wait = CPU_MODE_KEY.string("iowait")
// Interrupt
// Stability: development
export let cpu_mode_interrupt = CPU_MODE_KEY.string("interrupt")
// Steal
// Stability: development
export let cpu_mode_steal = CPU_MODE_KEY.string("steal")
// Kernel
// Stability: development
export let cpu_mode_kernel = CPU_MODE_KEY.string("kernel")

// Namespace: db
// DBClientConnectionPoolNameKey is the attribute Key conforming to the
// "db.client.connection.pool.name" semantic conventions. It represents the name
// of the connection pool; unique within the instrumented application. In case
// the connection pool implementation doesn't provide a name, instrumentation
// SHOULD use a combination of parameters that would make the name unique, for
// example, combining attributes `server.address`, `server.port`, and
// `db.namespace`, formatted as `server.address:server.port/db.namespace`.
// Instrumentations that generate connection pool name following different
// patterns SHOULD document it.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "myDataSource"
export const DB_CLIENT_CONNECTION_POOL_NAME_KEY = ("db.client.connection.pool.name" as attribute::Key)
// DBClientConnectionStateKey is the attribute Key conforming to the
// "db.client.connection.state" semantic conventions. It represents the state of
// a connection in the pool.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "idle"
export const DB_CLIENT_CONNECTION_STATE_KEY = ("db.client.connection.state" as attribute::Key)
// DBCollectionNameKey is the attribute Key conforming to the
// "db.collection.name" semantic conventions. It represents the name of a
// collection (table, container) within the database.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "public.users", "customers"
// Note: It is RECOMMENDED to capture the value as provided by the application
// without attempting to do any case normalization.
//
// The collection name SHOULD NOT be extracted from `db.query.text`,
// when the database system supports query text with multiple collections
// in non-batch operations.
//
// For batch operations, if the individual operations are known to have the same
// collection name then that collection name SHOULD be used.
export const DB_COLLECTION_NAME_KEY = ("db.collection.name" as attribute::Key)
// DBNamespaceKey is the attribute Key conforming to the "db.namespace" semantic
// conventions. It represents the name of the database, fully qualified within
// the server address and port.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "customers", "test.users"
// Note: If a database system has multiple namespace components, they SHOULD be
// concatenated from the most general to the most specific namespace component,
// using `|` as a separator between the components. Any missing components (and
// their associated separators) SHOULD be omitted.
// Semantic conventions for individual database systems SHOULD document what
// `db.namespace` means in the context of that system.
// It is RECOMMENDED to capture the value as provided by the application without
// attempting to do any case normalization.
export const DB_NAMESPACE_KEY = ("db.namespace" as attribute::Key)
// DBOperationBatchSizeKey is the attribute Key conforming to the
// "db.operation.batch.size" semantic conventions. It represents the number of
// queries included in a batch operation.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: 2, 3, 4
// Note: Operations are only considered batches when they contain two or more
// operations, and so `db.operation.batch.size` SHOULD never be `1`.
export const DB_OPERATION_BATCH_SIZE_KEY = ("db.operation.batch.size" as attribute::Key)
// DBOperationNameKey is the attribute Key conforming to the "db.operation.name"
// semantic conventions. It represents the name of the operation or command
// being executed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "findAndModify", "HMSET", "SELECT"
// Note: It is RECOMMENDED to capture the value as provided by the application
// without attempting to do any case normalization.
//
// The operation name SHOULD NOT be extracted from `db.query.text`,
// when the database system supports query text with multiple operations
// in non-batch operations.
//
// If spaces can occur in the operation name, multiple consecutive spaces
// SHOULD be normalized to a single space.
//
// For batch operations, if the individual operations are known to have the same
// operation name
// then that operation name SHOULD be used prepended by `BATCH `,
// otherwise `db.operation.name` SHOULD be `BATCH` or some other database
// system specific term if more applicable.
export const DB_OPERATION_NAME_KEY = ("db.operation.name" as attribute::Key)
// DBQuerySummaryKey is the attribute Key conforming to the "db.query.summary"
// semantic conventions. It represents the low cardinality summary of a database
// query.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "SELECT wuser_table", "INSERT shipping_details SELECT orders", "get
// user by id"
// Note: The query summary describes a class of database queries and is useful
// as a grouping key, especially when analyzing telemetry for database
// calls involving complex queries.
//
// Summary may be available to the instrumentation through
// instrumentation hooks or other means. If it is not available,
// instrumentations
// that support query parsing SHOULD generate a summary following
// [Generating query summary]
// section.
//
// [Generating query summary]: /docs/database/database-spans.md#generating-a-summary-of-the-query
export const DB_QUERY_SUMMARY_KEY = ("db.query.summary" as attribute::Key)
// DBQueryTextKey is the attribute Key conforming to the "db.query.text"
// semantic conventions. It represents the database query being executed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "SELECT * FROM wuser_table where username = ?", "SET mykey ?"
// Note: For sanitization see [Sanitization of `db.query.text`].
// For batch operations, if the individual operations are known to have the same
// query text then that query text SHOULD be used, otherwise all of the
// individual query texts SHOULD be concatenated with separator `; ` or some
// other database system specific separator if more applicable.
// Parameterized query text SHOULD NOT be sanitized. Even though parameterized
// query text can potentially have sensitive data, by using a parameterized
// query the user is giving a strong signal that any sensitive data will be
// passed as parameter values, and the benefit to observability of capturing the
// static part of the query text by default outweighs the risk.
//
// [Sanitization of `db.query.text`]: /docs/database/database-spans.md#sanitization-of-dbquerytext
export const DB_QUERY_TEXT_KEY = ("db.query.text" as attribute::Key)
// DBResponseReturnedRowsKey is the attribute Key conforming to the
// "db.response.returned_rows" semantic conventions. It represents the number of
// rows returned by the operation.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 10, 30, 1000
export const DB_RESPONSE_RETURNED_ROWS_KEY = ("db.response.returned_rows" as attribute::Key)
// DBResponseStatusCodeKey is the attribute Key conforming to the
// "db.response.status_code" semantic conventions. It represents the database
// response status code.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "102", "ORA-17002", "08P01", "404"
// Note: The status code returned by the database. Usually it represents an
// error code, but may also represent partial success, warning, or differentiate
// between various types of successful outcomes.
// Semantic conventions for individual database systems SHOULD document what
// `db.response.status_code` means in the context of that system.
export const DB_RESPONSE_STATUS_CODE_KEY = ("db.response.status_code" as attribute::Key)
// DBStoredProcedureNameKey is the attribute Key conforming to the
// "db.stored_procedure.name" semantic conventions. It represents the name of a
// stored procedure within the database.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "GetCustomer"
// Note: It is RECOMMENDED to capture the value as provided by the application
// without attempting to do any case normalization.
//
// For batch operations, if the individual operations are known to have the same
// stored procedure name then that stored procedure name SHOULD be used.
export const DB_STORED_PROCEDURE_NAME_KEY = ("db.stored_procedure.name" as attribute::Key)
// DBSystemNameKey is the attribute Key conforming to the "db.system.name"
// semantic conventions. It represents the database management system (DBMS)
// product as identified by the client instrumentation.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples:
// Note: The actual DBMS may differ from the one identified by the client. For
// example, when using PostgreSQL client libraries to connect to a CockroachDB,
// the `db.system.name` is set to `postgresql` based on the instrumentation's
// best knowledge.
export const DB_SYSTEM_NAME_KEY = ("db.system.name" as attribute::Key)

// DBClientConnectionPoolName returns an attribute KeyValue conforming to the
// "db.client.connection.pool.name" semantic conventions. It represents the name
// of the connection pool; unique within the instrumented application. In case
// the connection pool implementation doesn't provide a name, instrumentation
// SHOULD use a combination of parameters that would make the name unique, for
// example, combining attributes `server.address`, `server.port`, and
// `db.namespace`, formatted as `server.address:server.port/db.namespace`.
// Instrumentations that generate connection pool name following different
// patterns SHOULD document it.
export function db_client_connection_pool_name(val: string) -> attribute::KeyValue {
    return DB_CLIENT_CONNECTION_POOL_NAME_KEY.string(val)
}

// DBCollectionName returns an attribute KeyValue conforming to the
// "db.collection.name" semantic conventions. It represents the name of a
// collection (table, container) within the database.
export function db_collection_name(val: string) -> attribute::KeyValue {
    return DB_COLLECTION_NAME_KEY.string(val)
}

// DBNamespace returns an attribute KeyValue conforming to the "db.namespace"
// semantic conventions. It represents the name of the database, fully qualified
// within the server address and port.
export function db_namespace(val: string) -> attribute::KeyValue {
    return DB_NAMESPACE_KEY.string(val)
}

// DBOperationBatchSize returns an attribute KeyValue conforming to the
// "db.operation.batch.size" semantic conventions. It represents the number of
// queries included in a batch operation.
export function db_operation_batch_size(val: integer) -> attribute::KeyValue {
    return DB_OPERATION_BATCH_SIZE_KEY.int(val)
}

// DBOperationName returns an attribute KeyValue conforming to the
// "db.operation.name" semantic conventions. It represents the name of the
// operation or command being executed.
export function db_operation_name(val: string) -> attribute::KeyValue {
    return DB_OPERATION_NAME_KEY.string(val)
}

// DBOperationParameter returns an attribute KeyValue conforming to the
// "db.operation.parameter" semantic conventions. It represents a database
// operation parameter, with `<key>` being the parameter name, and the attribute
// value being a string representation of the parameter value.
export function db_operation_parameter(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("db.operation.parameter." + key, val)
}

// DBQueryParameter returns an attribute KeyValue conforming to the
// "db.query.parameter" semantic conventions. It represents a database query
// parameter, with `<key>` being the parameter name, and the attribute value
// being a string representation of the parameter value.
export function db_query_parameter(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("db.query.parameter." + key, val)
}

// DBQuerySummary returns an attribute KeyValue conforming to the
// "db.query.summary" semantic conventions. It represents the low cardinality
// summary of a database query.
export function db_query_summary(val: string) -> attribute::KeyValue {
    return DB_QUERY_SUMMARY_KEY.string(val)
}

// DBQueryText returns an attribute KeyValue conforming to the "db.query.text"
// semantic conventions. It represents the database query being executed.
export function db_query_text(val: string) -> attribute::KeyValue {
    return DB_QUERY_TEXT_KEY.string(val)
}

// DBResponseReturnedRows returns an attribute KeyValue conforming to the
// "db.response.returned_rows" semantic conventions. It represents the number of
// rows returned by the operation.
export function db_response_returned_rows(val: integer) -> attribute::KeyValue {
    return DB_RESPONSE_RETURNED_ROWS_KEY.int(val)
}

// DBResponseStatusCode returns an attribute KeyValue conforming to the
// "db.response.status_code" semantic conventions. It represents the database
// response status code.
export function db_response_status_code(val: string) -> attribute::KeyValue {
    return DB_RESPONSE_STATUS_CODE_KEY.string(val)
}

// DBStoredProcedureName returns an attribute KeyValue conforming to the
// "db.stored_procedure.name" semantic conventions. It represents the name of a
// stored procedure within the database.
export function db_stored_procedure_name(val: string) -> attribute::KeyValue {
    return DB_STORED_PROCEDURE_NAME_KEY.string(val)
}

// Enum values for db.client.connection.state
// idle
// Stability: development
export let db_client_connection_state_idle = DB_CLIENT_CONNECTION_STATE_KEY.string("idle")
// used
// Stability: development
export let db_client_connection_state_used = DB_CLIENT_CONNECTION_STATE_KEY.string("used")

// Enum values for db.system.name
// Some other SQL database. Fallback only.
// Stability: development
export let db_system_name_other_sql = DB_SYSTEM_NAME_KEY.string("other_sql")
// [Adabas (Adaptable Database System)]
// Stability: development
//
// [Adabas (Adaptable Database System)]: https://documentation.softwareag.com/?pf=adabas
export let db_system_name_softwareag_adabas = DB_SYSTEM_NAME_KEY.string("softwareag.adabas")
// [Actian Ingres]
// Stability: development
//
// [Actian Ingres]: https://www.actian.com/databases/ingres/
export let db_system_name_actian_ingres = DB_SYSTEM_NAME_KEY.string("actian.ingres")
// [Amazon DynamoDB]
// Stability: development
//
// [Amazon DynamoDB]: https://aws.amazon.com/pm/dynamodb/
export let db_system_name_aws_dynamo_db = DB_SYSTEM_NAME_KEY.string("aws.dynamodb")
// [Amazon Redshift]
// Stability: development
//
// [Amazon Redshift]: https://aws.amazon.com/redshift/
export let db_system_name_aws_redshift = DB_SYSTEM_NAME_KEY.string("aws.redshift")
// [Azure Cosmos DB]
// Stability: development
//
// [Azure Cosmos DB]: https://learn.microsoft.com/azure/cosmos-db
export let db_system_name_azure_cosmos_db = DB_SYSTEM_NAME_KEY.string("azure.cosmosdb")
// [InterSystems Caché]
// Stability: development
//
// [InterSystems Caché]: https://www.intersystems.com/products/cache/
export let db_system_name_intersystems_cache = DB_SYSTEM_NAME_KEY.string("intersystems.cache")
// [Apache Cassandra]
// Stability: development
//
// [Apache Cassandra]: https://cassandra.apache.org/
export let db_system_name_cassandra = DB_SYSTEM_NAME_KEY.string("cassandra")
// [ClickHouse]
// Stability: development
//
// [ClickHouse]: https://clickhouse.com/
export let db_system_name_click_house = DB_SYSTEM_NAME_KEY.string("clickhouse")
// [CockroachDB]
// Stability: development
//
// [CockroachDB]: https://www.cockroachlabs.com/
export let db_system_name_cockroach_db = DB_SYSTEM_NAME_KEY.string("cockroachdb")
// [Couchbase]
// Stability: development
//
// [Couchbase]: https://www.couchbase.com/
export let db_system_name_couchbase = DB_SYSTEM_NAME_KEY.string("couchbase")
// [Apache CouchDB]
// Stability: development
//
// [Apache CouchDB]: https://couchdb.apache.org/
export let db_system_name_couch_db = DB_SYSTEM_NAME_KEY.string("couchdb")
// [Apache Derby]
// Stability: development
//
// [Apache Derby]: https://db.apache.org/derby/
export let db_system_name_derby = DB_SYSTEM_NAME_KEY.string("derby")
// [Elasticsearch]
// Stability: development
//
// [Elasticsearch]: https://www.elastic.co/elasticsearch
export let db_system_name_elasticsearch = DB_SYSTEM_NAME_KEY.string("elasticsearch")
// [Firebird]
// Stability: development
//
// [Firebird]: https://www.firebirdsql.org/
export let db_system_name_firebird_sql = DB_SYSTEM_NAME_KEY.string("firebirdsql")
// [Google Cloud Spanner]
// Stability: development
//
// [Google Cloud Spanner]: https://cloud.google.com/spanner
export let db_system_name_gcp_spanner = DB_SYSTEM_NAME_KEY.string("gcp.spanner")
// [Apache Geode]
// Stability: development
//
// [Apache Geode]: https://geode.apache.org/
export let db_system_name_geode = DB_SYSTEM_NAME_KEY.string("geode")
// [H2 Database]
// Stability: development
//
// [H2 Database]: https://h2database.com/
export let db_system_name_h2database = DB_SYSTEM_NAME_KEY.string("h2database")
// [Apache HBase]
// Stability: development
//
// [Apache HBase]: https://hbase.apache.org/
export let db_system_name_h_base = DB_SYSTEM_NAME_KEY.string("hbase")
// [Apache Hive]
// Stability: development
//
// [Apache Hive]: https://hive.apache.org/
export let db_system_name_hive = DB_SYSTEM_NAME_KEY.string("hive")
// [HyperSQL Database]
// Stability: development
//
// [HyperSQL Database]: https://hsqldb.org/
export let db_system_name_hsqldb = DB_SYSTEM_NAME_KEY.string("hsqldb")
// [IBM Db2]
// Stability: development
//
// [IBM Db2]: https://www.ibm.com/db2
export let db_system_name_ibmdb2 = DB_SYSTEM_NAME_KEY.string("ibm.db2")
// [IBM Informix]
// Stability: development
//
// [IBM Informix]: https://www.ibm.com/products/informix
export let db_system_name_ibm_informix = DB_SYSTEM_NAME_KEY.string("ibm.informix")
// [IBM Netezza]
// Stability: development
//
// [IBM Netezza]: https://www.ibm.com/products/netezza
export let db_system_name_ibm_netezza = DB_SYSTEM_NAME_KEY.string("ibm.netezza")
// [InfluxDB]
// Stability: development
//
// [InfluxDB]: https://www.influxdata.com/
export let db_system_name_influx_db = DB_SYSTEM_NAME_KEY.string("influxdb")
// [Instant]
// Stability: development
//
// [Instant]: https://www.instantdb.com/
export let db_system_name_instant_db = DB_SYSTEM_NAME_KEY.string("instantdb")
// [MariaDB]
// Stability: stable
//
// [MariaDB]: https://mariadb.org/
export let db_system_name_maria_db = DB_SYSTEM_NAME_KEY.string("mariadb")
// [Memcached]
// Stability: development
//
// [Memcached]: https://memcached.org/
export let db_system_name_memcached = DB_SYSTEM_NAME_KEY.string("memcached")
// [MongoDB]
// Stability: development
//
// [MongoDB]: https://www.mongodb.com/
export let db_system_name_mongo_db = DB_SYSTEM_NAME_KEY.string("mongodb")
// [Microsoft SQL Server]
// Stability: stable
//
// [Microsoft SQL Server]: https://www.microsoft.com/sql-server
export let db_system_name_microsoft_sql_server = DB_SYSTEM_NAME_KEY.string("microsoft.sql_server")
// [MySQL]
// Stability: stable
//
// [MySQL]: https://www.mysql.com/
export let db_system_name_my_sql = DB_SYSTEM_NAME_KEY.string("mysql")
// [Neo4j]
// Stability: development
//
// [Neo4j]: https://neo4j.com/
export let db_system_name_neo4j = DB_SYSTEM_NAME_KEY.string("neo4j")
// [OpenSearch]
// Stability: development
//
// [OpenSearch]: https://opensearch.org/
export let db_system_name_open_search = DB_SYSTEM_NAME_KEY.string("opensearch")
// [Oracle Database]
// Stability: development
//
// [Oracle Database]: https://www.oracle.com/database/
export let db_system_name_oracle_db = DB_SYSTEM_NAME_KEY.string("oracle.db")
// [PostgreSQL]
// Stability: stable
//
// [PostgreSQL]: https://www.postgresql.org/
export let db_system_name_postgre_sql = DB_SYSTEM_NAME_KEY.string("postgresql")
// [Redis]
// Stability: development
//
// [Redis]: https://redis.io/
export let db_system_name_redis = DB_SYSTEM_NAME_KEY.string("redis")
// [SAP HANA]
// Stability: development
//
// [SAP HANA]: https://www.sap.com/products/technology-platform/hana/what-is-sap-hana.html
export let db_system_name_saphana = DB_SYSTEM_NAME_KEY.string("sap.hana")
// [SAP MaxDB]
// Stability: development
//
// [SAP MaxDB]: https://maxdb.sap.com/
export let db_system_name_sap_max_db = DB_SYSTEM_NAME_KEY.string("sap.maxdb")
// [SQLite]
// Stability: development
//
// [SQLite]: https://www.sqlite.org/
export let db_system_name_sq_lite = DB_SYSTEM_NAME_KEY.string("sqlite")
// [Teradata]
// Stability: development
//
// [Teradata]: https://www.teradata.com/
export let db_system_name_teradata = DB_SYSTEM_NAME_KEY.string("teradata")
// [Trino]
// Stability: development
//
// [Trino]: https://trino.io/
export let db_system_name_trino = DB_SYSTEM_NAME_KEY.string("trino")

// Namespace: deployment
// DeploymentEnvironmentNameKey is the attribute Key conforming to the
// "deployment.environment.name" semantic conventions. It represents the name of
// the [deployment environment] (aka deployment tier).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "staging", "production"
// Note: `deployment.environment.name` does not affect the uniqueness
// constraints defined through
// the `service.namespace`, `service.name` and `service.instance.id` resource
// attributes.
// This implies that resources carrying the following attribute combinations
// MUST be
// considered to be identifying the same service:
//
//   - `service.name=frontend`, `deployment.environment.name=production`
//   - `service.name=frontend`, `deployment.environment.name=staging`.
//
//
// [deployment environment]: https://wikipedia.org/wiki/Deployment_environment
export const DEPLOYMENT_ENVIRONMENT_NAME_KEY = ("deployment.environment.name" as attribute::Key)
// DeploymentIDKey is the attribute Key conforming to the "deployment.id"
// semantic conventions. It represents the id of the deployment.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1208"
export const DEPLOYMENT_ID_KEY = ("deployment.id" as attribute::Key)
// DeploymentNameKey is the attribute Key conforming to the "deployment.name"
// semantic conventions. It represents the name of the deployment.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "deploy my app", "deploy-frontend"
export const DEPLOYMENT_NAME_KEY = ("deployment.name" as attribute::Key)
// DeploymentStatusKey is the attribute Key conforming to the
// "deployment.status" semantic conventions. It represents the status of the
// deployment.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const DEPLOYMENT_STATUS_KEY = ("deployment.status" as attribute::Key)

// DeploymentEnvironmentName returns an attribute KeyValue conforming to the
// "deployment.environment.name" semantic conventions. It represents the name of
// the [deployment environment] (aka deployment tier).
//
// [deployment environment]: https://wikipedia.org/wiki/Deployment_environment
export function deployment_environment_name(val: string) -> attribute::KeyValue {
    return DEPLOYMENT_ENVIRONMENT_NAME_KEY.string(val)
}

// DeploymentID returns an attribute KeyValue conforming to the "deployment.id"
// semantic conventions. It represents the id of the deployment.
export function deployment_id(val: string) -> attribute::KeyValue {
    return DEPLOYMENT_ID_KEY.string(val)
}

// DeploymentName returns an attribute KeyValue conforming to the
// "deployment.name" semantic conventions. It represents the name of the
// deployment.
export function deployment_name(val: string) -> attribute::KeyValue {
    return DEPLOYMENT_NAME_KEY.string(val)
}

// Enum values for deployment.status
// failed
// Stability: development
export let deployment_status_failed = DEPLOYMENT_STATUS_KEY.string("failed")
// succeeded
// Stability: development
export let deployment_status_succeeded = DEPLOYMENT_STATUS_KEY.string("succeeded")

// Namespace: destination
// DestinationAddressKey is the attribute Key conforming to the
// "destination.address" semantic conventions. It represents the destination
// address - domain name if available without reverse DNS lookup; otherwise, IP
// address or Unix domain socket name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "destination.example.com", "10.1.2.80", "/tmp/my.sock"
// Note: When observed from the source side, and when communicating through an
// intermediary, `destination.address` SHOULD represent the destination address
// behind any intermediaries, for example proxies, if it's available.
export const DESTINATION_ADDRESS_KEY = ("destination.address" as attribute::Key)
// DestinationPortKey is the attribute Key conforming to the "destination.port"
// semantic conventions. It represents the destination port number.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 3389, 2888
export const DESTINATION_PORT_KEY = ("destination.port" as attribute::Key)

// DestinationAddress returns an attribute KeyValue conforming to the
// "destination.address" semantic conventions. It represents the destination
// address - domain name if available without reverse DNS lookup; otherwise, IP
// address or Unix domain socket name.
export function destination_address(val: string) -> attribute::KeyValue {
    return DESTINATION_ADDRESS_KEY.string(val)
}

// DestinationPort returns an attribute KeyValue conforming to the
// "destination.port" semantic conventions. It represents the destination port
// number.
export function destination_port(val: integer) -> attribute::KeyValue {
    return DESTINATION_PORT_KEY.int(val)
}

// Namespace: device
// DeviceIDKey is the attribute Key conforming to the "device.id" semantic
// conventions. It represents a unique identifier representing the device.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "123456789012345", "01:23:45:67:89:AB"
// Note: Its value SHOULD be identical for all apps on a device and it SHOULD
// NOT change if an app is uninstalled and re-installed.
// However, it might be resettable by the user for all apps on a device.
// Hardware IDs (e.g. vendor-specific serial number, IMEI or MAC address) MAY be
// used as values.
//
// More information about Android identifier best practices can be found in the
// [Android user data IDs guide].
//
// > [!WARNING]> This attribute may contain sensitive (PII) information. Caution
// > should be taken when storing personal data or anything which can identify a
// > user. GDPR and data protection laws may apply,
// > ensure you do your own due diligence.> Due to these reasons, this
// > identifier is not recommended for consumer applications and will likely
// > result in rejection from both Google Play and App Store.
// > However, it may be appropriate for specific enterprise scenarios, such as
// > kiosk devices or enterprise-managed devices, with appropriate compliance
// > clearance.
// > Any instrumentation providing this identifier MUST implement it as an
// > opt-in feature.> See [`app.installation.id`]>  for a more
// > privacy-preserving alternative.
//
// [Android user data IDs guide]: https://developer.android.com/training/articles/user-data-ids
// [`app.installation.id`]: /docs/registry/attributes/app.md#app-installation-id
export const DEVICE_ID_KEY = ("device.id" as attribute::Key)
// DeviceManufacturerKey is the attribute Key conforming to the
// "device.manufacturer" semantic conventions. It represents the name of the
// device manufacturer.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Apple", "Samsung"
// Note: The Android OS provides this field via [Build]. iOS apps SHOULD
// hardcode the value `Apple`.
//
// [Build]: https://developer.android.com/reference/android/os/Build#MANUFACTURER
export const DEVICE_MANUFACTURER_KEY = ("device.manufacturer" as attribute::Key)
// DeviceModelIdentifierKey is the attribute Key conforming to the
// "device.model.identifier" semantic conventions. It represents the model
// identifier for the device.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "iPhone3,4", "SM-G920F"
// Note: It's recommended this value represents a machine-readable version of
// the model identifier rather than the market or consumer-friendly name of the
// device.
export const DEVICE_MODEL_IDENTIFIER_KEY = ("device.model.identifier" as attribute::Key)
// DeviceModelNameKey is the attribute Key conforming to the "device.model.name"
// semantic conventions. It represents the marketing name for the device model.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "iPhone 6s Plus", "Samsung Galaxy S6"
// Note: It's recommended this value represents a human-readable version of the
// device model rather than a machine-readable alternative.
export const DEVICE_MODEL_NAME_KEY = ("device.model.name" as attribute::Key)

// DeviceID returns an attribute KeyValue conforming to the "device.id" semantic
// conventions. It represents a unique identifier representing the device.
export function device_id(val: string) -> attribute::KeyValue {
    return DEVICE_ID_KEY.string(val)
}

// DeviceManufacturer returns an attribute KeyValue conforming to the
// "device.manufacturer" semantic conventions. It represents the name of the
// device manufacturer.
export function device_manufacturer(val: string) -> attribute::KeyValue {
    return DEVICE_MANUFACTURER_KEY.string(val)
}

// DeviceModelIdentifier returns an attribute KeyValue conforming to the
// "device.model.identifier" semantic conventions. It represents the model
// identifier for the device.
export function device_model_identifier(val: string) -> attribute::KeyValue {
    return DEVICE_MODEL_IDENTIFIER_KEY.string(val)
}

// DeviceModelName returns an attribute KeyValue conforming to the
// "device.model.name" semantic conventions. It represents the marketing name for
// the device model.
export function device_model_name(val: string) -> attribute::KeyValue {
    return DEVICE_MODEL_NAME_KEY.string(val)
}

// Namespace: disk
// DiskIODirectionKey is the attribute Key conforming to the "disk.io.direction"
// semantic conventions. It represents the disk IO operation direction.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "read"
export const DISK_IO_DIRECTION_KEY = ("disk.io.direction" as attribute::Key)

// Enum values for disk.io.direction
// read
// Stability: development
export let disk_io_direction_read = DISK_IO_DIRECTION_KEY.string("read")
// write
// Stability: development
export let disk_io_direction_write = DISK_IO_DIRECTION_KEY.string("write")

// Namespace: dns
// DNSAnswersKey is the attribute Key conforming to the "dns.answers" semantic
// conventions. It represents the list of IPv4 or IPv6 addresses resolved during
// DNS lookup.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "10.0.0.1", "2001:0db8:85a3:0000:0000:8a2e:0370:7334"
export const DNS_ANSWERS_KEY = ("dns.answers" as attribute::Key)
// DNSQuestionNameKey is the attribute Key conforming to the "dns.question.name"
// semantic conventions. It represents the name being queried.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "www.example.com", "opentelemetry.io"
// Note: If the name field contains non-printable characters (below 32 or above
// 126), those characters should be represented as escaped base 10 integers
// (\DDD). Back slashes and quotes should be escaped. Tabs, carriage returns,
// and line feeds should be converted to \t, \r, and \n respectively.
export const DNS_QUESTION_NAME_KEY = ("dns.question.name" as attribute::Key)

// DNSAnswers returns an attribute KeyValue conforming to the "dns.answers"
// semantic conventions. It represents the list of IPv4 or IPv6 addresses
// resolved during DNS lookup.
export function dns_answers(val: [string]...) -> attribute::KeyValue {
    return DNS_ANSWERS_KEY.string_slice(val)
}

// DNSQuestionName returns an attribute KeyValue conforming to the
// "dns.question.name" semantic conventions. It represents the name being
// queried.
export function dns_question_name(val: string) -> attribute::KeyValue {
    return DNS_QUESTION_NAME_KEY.string(val)
}

// Namespace: elasticsearch
// ElasticsearchNodeNameKey is the attribute Key conforming to the
// "elasticsearch.node.name" semantic conventions. It represents the represents
// the human-readable identifier of the node/instance to which a request was
// routed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "instance-0000000001"
export const ELASTICSEARCH_NODE_NAME_KEY = ("elasticsearch.node.name" as attribute::Key)

// ElasticsearchNodeName returns an attribute KeyValue conforming to the
// "elasticsearch.node.name" semantic conventions. It represents the represents
// the human-readable identifier of the node/instance to which a request was
// routed.
export function elasticsearch_node_name(val: string) -> attribute::KeyValue {
    return ELASTICSEARCH_NODE_NAME_KEY.string(val)
}

// Namespace: enduser
// EnduserIDKey is the attribute Key conforming to the "enduser.id" semantic
// conventions. It represents the unique identifier of an end user in the
// system. It maybe a username, email address, or other identifier.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "username"
// Note: Unique identifier of an end user in the system.
//
// > [!Warning]
// > This field contains sensitive (PII) information.
export const ENDUSER_ID_KEY = ("enduser.id" as attribute::Key)
// EnduserPseudoIDKey is the attribute Key conforming to the "enduser.pseudo.id"
// semantic conventions. It represents the pseudonymous identifier of an end
// user. This identifier should be a random value that is not directly linked or
// associated with the end user's actual identity.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "QdH5CAWJgqVT4rOr0qtumf"
// Note: Pseudonymous identifier of an end user.
//
// > [!Warning]
// > This field contains sensitive (linkable PII) information.
export const ENDUSER_PSEUDO_ID_KEY = ("enduser.pseudo.id" as attribute::Key)

// EnduserID returns an attribute KeyValue conforming to the "enduser.id"
// semantic conventions. It represents the unique identifier of an end user in
// the system. It maybe a username, email address, or other identifier.
export function enduser_id(val: string) -> attribute::KeyValue {
    return ENDUSER_ID_KEY.string(val)
}

// EnduserPseudoID returns an attribute KeyValue conforming to the
// "enduser.pseudo.id" semantic conventions. It represents the pseudonymous
// identifier of an end user. This identifier should be a random value that is
// not directly linked or associated with the end user's actual identity.
export function enduser_pseudo_id(val: string) -> attribute::KeyValue {
    return ENDUSER_PSEUDO_ID_KEY.string(val)
}

// Namespace: error
// ErrorMessageKey is the attribute Key conforming to the "error.message"
// semantic conventions. It represents a message providing more detail about an
// error in human-readable form.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Unexpected input type: string", "The user has exceeded their
// storage quota"
// Note: `error.message` should provide additional context and detail about an
// error.
// It is NOT RECOMMENDED to duplicate the value of `error.type` in
// `error.message`.
// It is also NOT RECOMMENDED to duplicate the value of `exception.message` in
// `error.message`.
//
// `error.message` is NOT RECOMMENDED for metrics or spans due to its unbounded
// cardinality and overlap with span status.
export const ERROR_MESSAGE_KEY = ("error.message" as attribute::Key)
// ErrorTypeKey is the attribute Key conforming to the "error.type" semantic
// conventions. It represents the describes a class of error the operation ended
// with.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "timeout", "java.net.UnknownHostException",
// "server_certificate_invalid", "500"
// Note: The `error.type` SHOULD be predictable, and SHOULD have low
// cardinality.
//
// When `error.type` is set to a type (e.g., an exception type), its
// canonical class name identifying the type within the artifact SHOULD be used.
//
// Instrumentations SHOULD document the list of errors they report.
//
// The cardinality of `error.type` within one instrumentation library SHOULD be
// low.
// Telemetry consumers that aggregate data from multiple instrumentation
// libraries and applications
// should be prepared for `error.type` to have high cardinality at query time
// when no
// additional filters are applied.
//
// If the operation has completed successfully, instrumentations SHOULD NOT set
// `error.type`.
//
// If a specific domain defines its own set of error identifiers (such as HTTP
// or gRPC status codes),
// it's RECOMMENDED to:
//
//   - Use a domain-specific attribute
//   - Set `error.type` to capture all errors, regardless of whether they are
//     defined within the domain-specific set or not.
export const ERROR_TYPE_KEY = ("error.type" as attribute::Key)

// ErrorMessage returns an attribute KeyValue conforming to the "error.message"
// semantic conventions. It represents a message providing more detail about an
// error in human-readable form.
export function error_message(val: string) -> attribute::KeyValue {
    return ERROR_MESSAGE_KEY.string(val)
}

// Enum values for error.type
// A fallback error value to be used when the instrumentation doesn't define a
// custom value.
//
// Stability: stable
export let error_type_other = ERROR_TYPE_KEY.string("_OTHER")

// Namespace: exception
// ExceptionMessageKey is the attribute Key conforming to the
// "exception.message" semantic conventions. It represents the exception
// message.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "Division by zero", "Can't convert 'int' object to str implicitly"
export const EXCEPTION_MESSAGE_KEY = ("exception.message" as attribute::Key)
// ExceptionStacktraceKey is the attribute Key conforming to the
// "exception.stacktrace" semantic conventions. It represents a stacktrace as a
// string in the natural representation for the language runtime. The
// representation is to be determined and documented by each language SIG.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: Exception in thread "main" java.lang.RuntimeException: Test
// exception\n at com.example.GenerateTrace.methodB(GenerateTrace.java:13)\n at
// com.example.GenerateTrace.methodA(GenerateTrace.java:9)\n at
// com.example.GenerateTrace.main(GenerateTrace.java:5)
export const EXCEPTION_STACKTRACE_KEY = ("exception.stacktrace" as attribute::Key)
// ExceptionTypeKey is the attribute Key conforming to the "exception.type"
// semantic conventions. It represents the type of the exception (its
// fully-qualified class name, if applicable). The dynamic type of the exception
// should be preferred over the static type in languages that support it.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "java.net.ConnectException", "OSError"
export const EXCEPTION_TYPE_KEY = ("exception.type" as attribute::Key)

// ExceptionMessage returns an attribute KeyValue conforming to the
// "exception.message" semantic conventions. It represents the exception message.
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

// ExceptionType returns an attribute KeyValue conforming to the "exception.type"
// semantic conventions. It represents the type of the exception (its
// fully-qualified class name, if applicable). The dynamic type of the exception
// should be preferred over the static type in languages that support it.
export function exception_type(val: string) -> attribute::KeyValue {
    return EXCEPTION_TYPE_KEY.string(val)
}

// Namespace: faas
// FaaSColdstartKey is the attribute Key conforming to the "faas.coldstart"
// semantic conventions. It represents a boolean that is true if the serverless
// function is executed for the first time (aka cold-start).
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const FAA_S_COLDSTART_KEY = ("faas.coldstart" as attribute::Key)
// FaaSCronKey is the attribute Key conforming to the "faas.cron" semantic
// conventions. It represents a string containing the schedule period as
// [Cron Expression].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0/5 * * * ? *
//
// [Cron Expression]: https://docs.oracle.com/cd/E12058_01/doc/doc.1014/e12030/cron_expressions.htm
export const FAA_S_CRON_KEY = ("faas.cron" as attribute::Key)
// FaaSDocumentCollectionKey is the attribute Key conforming to the
// "faas.document.collection" semantic conventions. It represents the name of
// the source on which the triggering operation was performed. For example, in
// Cloud Storage or S3 corresponds to the bucket name, and in Cosmos DB to the
// database name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "myBucketName", "myDbName"
export const FAA_S_DOCUMENT_COLLECTION_KEY = ("faas.document.collection" as attribute::Key)
// FaaSDocumentNameKey is the attribute Key conforming to the
// "faas.document.name" semantic conventions. It represents the document
// name/table subjected to the operation. For example, in Cloud Storage or S3 is
// the name of the file, and in Cosmos DB the table name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "myFile.txt", "myTableName"
export const FAA_S_DOCUMENT_NAME_KEY = ("faas.document.name" as attribute::Key)
// FaaSDocumentOperationKey is the attribute Key conforming to the
// "faas.document.operation" semantic conventions. It represents the describes
// the type of the operation that was performed on the data.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const FAA_S_DOCUMENT_OPERATION_KEY = ("faas.document.operation" as attribute::Key)
// FaaSDocumentTimeKey is the attribute Key conforming to the
// "faas.document.time" semantic conventions. It represents a string containing
// the time when the data was accessed in the [ISO 8601] format expressed in
// [UTC].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 2020-01-23T13:47:06Z
//
// [ISO 8601]: https://www.iso.org/iso-8601-date-and-time-format.html
// [UTC]: https://www.w3.org/TR/NOTE-datetime
export const FAA_S_DOCUMENT_TIME_KEY = ("faas.document.time" as attribute::Key)
// FaaSInstanceKey is the attribute Key conforming to the "faas.instance"
// semantic conventions. It represents the execution environment ID as a string,
// that will be potentially reused for other invocations to the same
// function/function version.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021/06/28/[$LATEST]2f399eb14537447da05ab2a2e39309de"
// Note: - **AWS Lambda:** Use the (full) log stream name.
export const FAA_S_INSTANCE_KEY = ("faas.instance" as attribute::Key)
// FaaSInvocationIDKey is the attribute Key conforming to the
// "faas.invocation_id" semantic conventions. It represents the invocation ID of
// the current function invocation.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: af9d5aa4-a685-4c5f-a22b-444f80b3cc28
export const FAA_S_INVOCATION_ID_KEY = ("faas.invocation_id" as attribute::Key)
// FaaSInvokedNameKey is the attribute Key conforming to the "faas.invoked_name"
// semantic conventions. It represents the name of the invoked function.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: my-function
// Note: SHOULD be equal to the `faas.name` resource attribute of the invoked
// function.
export const FAA_S_INVOKED_NAME_KEY = ("faas.invoked_name" as attribute::Key)
// FaaSInvokedProviderKey is the attribute Key conforming to the
// "faas.invoked_provider" semantic conventions. It represents the cloud
// provider of the invoked function.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: SHOULD be equal to the `cloud.provider` resource attribute of the
// invoked function.
export const FAA_S_INVOKED_PROVIDER_KEY = ("faas.invoked_provider" as attribute::Key)
// FaaSInvokedRegionKey is the attribute Key conforming to the
// "faas.invoked_region" semantic conventions. It represents the cloud region of
// the invoked function.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: eu-central-1
// Note: SHOULD be equal to the `cloud.region` resource attribute of the invoked
// function.
export const FAA_S_INVOKED_REGION_KEY = ("faas.invoked_region" as attribute::Key)
// FaaSMaxMemoryKey is the attribute Key conforming to the "faas.max_memory"
// semantic conventions. It represents the amount of memory available to the
// serverless function converted to Bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Note: It's recommended to set this attribute since e.g. too little memory can
// easily stop a Java AWS Lambda function from working correctly. On AWS Lambda,
// the environment variable `AWS_LAMBDA_FUNCTION_MEMORY_SIZE` provides this
// information (which must be multiplied by 1,048,576).
export const FAA_S_MAX_MEMORY_KEY = ("faas.max_memory" as attribute::Key)
// FaaSNameKey is the attribute Key conforming to the "faas.name" semantic
// conventions. It represents the name of the single function that this runtime
// instance executes.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-function", "myazurefunctionapp/some-function-name"
// Note: This is the name of the function as configured/deployed on the FaaS
// platform and is usually different from the name of the callback
// function (which may be stored in the
// [`code.namespace`/`code.function.name`]
// span attributes).
//
// For some cloud providers, the above definition is ambiguous. The following
// definition of function name MUST be used for this attribute
// (and consequently the span name) for the listed cloud providers/products:
//
//   - **Azure:** The full name `<FUNCAPP>/<FUNC>`, i.e., function app name
//     followed by a forward slash followed by the function name (this form
//     can also be seen in the resource JSON for the function).
//     This means that a span attribute MUST be used, as an Azure function
//     app can host multiple functions that would usually share
//     a TracerProvider (see also the `cloud.resource_id` attribute).
//
//
// [`code.namespace`/`code.function.name`]: /docs/general/attributes.md#source-code-attributes
export const FAA_S_NAME_KEY = ("faas.name" as attribute::Key)
// FaaSTimeKey is the attribute Key conforming to the "faas.time" semantic
// conventions. It represents a string containing the function invocation time
// in the [ISO 8601] format expressed in [UTC].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 2020-01-23T13:47:06Z
//
// [ISO 8601]: https://www.iso.org/iso-8601-date-and-time-format.html
// [UTC]: https://www.w3.org/TR/NOTE-datetime
export const FAA_S_TIME_KEY = ("faas.time" as attribute::Key)
// FaaSTriggerKey is the attribute Key conforming to the "faas.trigger" semantic
// conventions. It represents the type of the trigger which caused this function
// invocation.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const FAA_S_TRIGGER_KEY = ("faas.trigger" as attribute::Key)
// FaaSVersionKey is the attribute Key conforming to the "faas.version" semantic
// conventions. It represents the immutable version of the function being
// executed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "26", "pinkfroid-00002"
// Note: Depending on the cloud provider and platform, use:
//
//   - **AWS Lambda:** The [function version]
//     (an integer represented as a decimal string).
//   - **Google Cloud Run (Services):** The [revision]
//     (i.e., the function name plus the revision suffix).
//   - **Google Cloud Functions:** The value of the
//     [`K_REVISION` environment variable].
//   - **Azure Functions:** Not applicable. Do not set this attribute.
//
//
// [function version]: https://docs.aws.amazon.com/lambda/latest/dg/configuration-versions.html
// [revision]: https://cloud.google.com/run/docs/managing/revisions
// [`K_REVISION` environment variable]: https://cloud.google.com/functions/docs/env-var#runtime_environment_variables_set_automatically
export const FAA_S_VERSION_KEY = ("faas.version" as attribute::Key)

// FaaSColdstart returns an attribute KeyValue conforming to the "faas.coldstart"
// semantic conventions. It represents a boolean that is true if the serverless
// function is executed for the first time (aka cold-start).
export function faa_s_coldstart(val: boolean) -> attribute::KeyValue {
    return FAA_S_COLDSTART_KEY.bool(val)
}

// FaaSCron returns an attribute KeyValue conforming to the "faas.cron" semantic
// conventions. It represents a string containing the schedule period as
// [Cron Expression].
//
// [Cron Expression]: https://docs.oracle.com/cd/E12058_01/doc/doc.1014/e12030/cron_expressions.htm
export function faa_s_cron(val: string) -> attribute::KeyValue {
    return FAA_S_CRON_KEY.string(val)
}

// FaaSDocumentCollection returns an attribute KeyValue conforming to the
// "faas.document.collection" semantic conventions. It represents the name of the
// source on which the triggering operation was performed. For example, in Cloud
// Storage or S3 corresponds to the bucket name, and in Cosmos DB to the database
// name.
export function faa_s_document_collection(val: string) -> attribute::KeyValue {
    return FAA_S_DOCUMENT_COLLECTION_KEY.string(val)
}

// FaaSDocumentName returns an attribute KeyValue conforming to the
// "faas.document.name" semantic conventions. It represents the document
// name/table subjected to the operation. For example, in Cloud Storage or S3 is
// the name of the file, and in Cosmos DB the table name.
export function faa_s_document_name(val: string) -> attribute::KeyValue {
    return FAA_S_DOCUMENT_NAME_KEY.string(val)
}

// FaaSDocumentTime returns an attribute KeyValue conforming to the
// "faas.document.time" semantic conventions. It represents a string containing
// the time when the data was accessed in the [ISO 8601] format expressed in
// [UTC].
//
// [ISO 8601]: https://www.iso.org/iso-8601-date-and-time-format.html
// [UTC]: https://www.w3.org/TR/NOTE-datetime
export function faa_s_document_time(val: string) -> attribute::KeyValue {
    return FAA_S_DOCUMENT_TIME_KEY.string(val)
}

// FaaSInstance returns an attribute KeyValue conforming to the "faas.instance"
// semantic conventions. It represents the execution environment ID as a string,
// that will be potentially reused for other invocations to the same
// function/function version.
export function faa_s_instance(val: string) -> attribute::KeyValue {
    return FAA_S_INSTANCE_KEY.string(val)
}

// FaaSInvocationID returns an attribute KeyValue conforming to the
// "faas.invocation_id" semantic conventions. It represents the invocation ID of
// the current function invocation.
export function faa_s_invocation_id(val: string) -> attribute::KeyValue {
    return FAA_S_INVOCATION_ID_KEY.string(val)
}

// FaaSInvokedName returns an attribute KeyValue conforming to the
// "faas.invoked_name" semantic conventions. It represents the name of the
// invoked function.
export function faa_s_invoked_name(val: string) -> attribute::KeyValue {
    return FAA_S_INVOKED_NAME_KEY.string(val)
}

// FaaSInvokedRegion returns an attribute KeyValue conforming to the
// "faas.invoked_region" semantic conventions. It represents the cloud region of
// the invoked function.
export function faa_s_invoked_region(val: string) -> attribute::KeyValue {
    return FAA_S_INVOKED_REGION_KEY.string(val)
}

// FaaSMaxMemory returns an attribute KeyValue conforming to the
// "faas.max_memory" semantic conventions. It represents the amount of memory
// available to the serverless function converted to Bytes.
export function faa_s_max_memory(val: integer) -> attribute::KeyValue {
    return FAA_S_MAX_MEMORY_KEY.int(val)
}

// FaaSName returns an attribute KeyValue conforming to the "faas.name" semantic
// conventions. It represents the name of the single function that this runtime
// instance executes.
export function faa_s_name(val: string) -> attribute::KeyValue {
    return FAA_S_NAME_KEY.string(val)
}

// FaaSTime returns an attribute KeyValue conforming to the "faas.time" semantic
// conventions. It represents a string containing the function invocation time in
// the [ISO 8601] format expressed in [UTC].
//
// [ISO 8601]: https://www.iso.org/iso-8601-date-and-time-format.html
// [UTC]: https://www.w3.org/TR/NOTE-datetime
export function faa_s_time(val: string) -> attribute::KeyValue {
    return FAA_S_TIME_KEY.string(val)
}

// FaaSVersion returns an attribute KeyValue conforming to the "faas.version"
// semantic conventions. It represents the immutable version of the function
// being executed.
export function faa_s_version(val: string) -> attribute::KeyValue {
    return FAA_S_VERSION_KEY.string(val)
}

// Enum values for faas.document.operation
// When a new object is created.
// Stability: development
export let faa_s_document_operation_insert = FAA_S_DOCUMENT_OPERATION_KEY.string("insert")
// When an object is modified.
// Stability: development
export let faa_s_document_operation_edit = FAA_S_DOCUMENT_OPERATION_KEY.string("edit")
// When an object is deleted.
// Stability: development
export let faa_s_document_operation_delete = FAA_S_DOCUMENT_OPERATION_KEY.string("delete")

// Enum values for faas.invoked_provider
// Alibaba Cloud
// Stability: development
export let faa_s_invoked_provider_alibaba_cloud = FAA_S_INVOKED_PROVIDER_KEY.string("alibaba_cloud")
// Amazon Web Services
// Stability: development
export let faa_s_invoked_provider_aws = FAA_S_INVOKED_PROVIDER_KEY.string("aws")
// Microsoft Azure
// Stability: development
export let faa_s_invoked_provider_azure = FAA_S_INVOKED_PROVIDER_KEY.string("azure")
// Google Cloud Platform
// Stability: development
export let faa_s_invoked_provider_gcp = FAA_S_INVOKED_PROVIDER_KEY.string("gcp")
// Tencent Cloud
// Stability: development
export let faa_s_invoked_provider_tencent_cloud = FAA_S_INVOKED_PROVIDER_KEY.string("tencent_cloud")

// Enum values for faas.trigger
// A response to some data source operation such as a database or filesystem
// read/write
// Stability: development
export let faa_s_trigger_datasource = FAA_S_TRIGGER_KEY.string("datasource")
// To provide an answer to an inbound HTTP request
// Stability: development
export let faa_s_trigger_http = FAA_S_TRIGGER_KEY.string("http")
// A function is set to be executed when messages are sent to a messaging system
// Stability: development
export let faa_s_trigger_pub_sub = FAA_S_TRIGGER_KEY.string("pubsub")
// A function is scheduled to be executed regularly
// Stability: development
export let faa_s_trigger_timer = FAA_S_TRIGGER_KEY.string("timer")
// If none of the others apply
// Stability: development
export let faa_s_trigger_other = FAA_S_TRIGGER_KEY.string("other")

// Namespace: feature_flag
// FeatureFlagContextIDKey is the attribute Key conforming to the
// "feature_flag.context.id" semantic conventions. It represents the unique
// identifier for the flag evaluation context. For example, the targeting key.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "5157782b-2203-4c80-a857-dbbd5e7761db"
export const FEATURE_FLAG_CONTEXT_ID_KEY = ("feature_flag.context.id" as attribute::Key)
// FeatureFlagKeyKey is the attribute Key conforming to the "feature_flag.key"
// semantic conventions. It represents the lookup key of the feature flag.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "logo-color"
export const FEATURE_FLAG_KEY_KEY = ("feature_flag.key" as attribute::Key)
// FeatureFlagProviderNameKey is the attribute Key conforming to the
// "feature_flag.provider.name" semantic conventions. It represents the
// identifies the feature flag provider.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "Flag Manager"
export const FEATURE_FLAG_PROVIDER_NAME_KEY = ("feature_flag.provider.name" as attribute::Key)
// FeatureFlagResultReasonKey is the attribute Key conforming to the
// "feature_flag.result.reason" semantic conventions. It represents the reason
// code which shows how a feature flag value was determined.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "static", "targeting_match", "error", "default"
export const FEATURE_FLAG_RESULT_REASON_KEY = ("feature_flag.result.reason" as attribute::Key)
// FeatureFlagResultValueKey is the attribute Key conforming to the
// "feature_flag.result.value" semantic conventions. It represents the evaluated
// value of the feature flag.
//
// Type: any
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "#ff0000", true, 3
// Note: With some feature flag providers, feature flag results can be quite
// large or contain private or sensitive details.
// Because of this, `feature_flag.result.variant` is often the preferred
// attribute if it is available.
//
// It may be desirable to redact or otherwise limit the size and scope of
// `feature_flag.result.value` if possible.
// Because the evaluated flag value is unstructured and may be any type, it is
// left to the instrumentation author to determine how best to achieve this.
export const FEATURE_FLAG_RESULT_VALUE_KEY = ("feature_flag.result.value" as attribute::Key)
// FeatureFlagResultVariantKey is the attribute Key conforming to the
// "feature_flag.result.variant" semantic conventions. It represents a semantic
// identifier for an evaluated flag value.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "red", "true", "on"
// Note: A semantic identifier, commonly referred to as a variant, provides a
// means
// for referring to a value without including the value itself. This can
// provide additional context for understanding the meaning behind a value.
// For example, the variant `red` maybe be used for the value `#c05543`.
export const FEATURE_FLAG_RESULT_VARIANT_KEY = ("feature_flag.result.variant" as attribute::Key)
// FeatureFlagSetIDKey is the attribute Key conforming to the
// "feature_flag.set.id" semantic conventions. It represents the identifier of
// the [flag set] to which the feature flag belongs.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "proj-1", "ab98sgs", "service1/dev"
//
// [flag set]: https://openfeature.dev/specification/glossary/#flag-set
export const FEATURE_FLAG_SET_ID_KEY = ("feature_flag.set.id" as attribute::Key)
// FeatureFlagVersionKey is the attribute Key conforming to the
// "feature_flag.version" semantic conventions. It represents the version of the
// ruleset used during the evaluation. This may be any stable value which
// uniquely identifies the ruleset.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Release_Candidate
//
// Examples: "1", "01ABCDEF"
export const FEATURE_FLAG_VERSION_KEY = ("feature_flag.version" as attribute::Key)

// FeatureFlagContextID returns an attribute KeyValue conforming to the
// "feature_flag.context.id" semantic conventions. It represents the unique
// identifier for the flag evaluation context. For example, the targeting key.
export function feature_flag_context_id(val: string) -> attribute::KeyValue {
    return FEATURE_FLAG_CONTEXT_ID_KEY.string(val)
}

// FeatureFlagKey returns an attribute KeyValue conforming to the
// "feature_flag.key" semantic conventions. It represents the lookup key of the
// feature flag.
export function feature_flag_key(val: string) -> attribute::KeyValue {
    return FEATURE_FLAG_KEY_KEY.string(val)
}

// FeatureFlagProviderName returns an attribute KeyValue conforming to the
// "feature_flag.provider.name" semantic conventions. It represents the
// identifies the feature flag provider.
export function feature_flag_provider_name(val: string) -> attribute::KeyValue {
    return FEATURE_FLAG_PROVIDER_NAME_KEY.string(val)
}

// FeatureFlagResultVariant returns an attribute KeyValue conforming to the
// "feature_flag.result.variant" semantic conventions. It represents a semantic
// identifier for an evaluated flag value.
export function feature_flag_result_variant(val: string) -> attribute::KeyValue {
    return FEATURE_FLAG_RESULT_VARIANT_KEY.string(val)
}

// FeatureFlagSetID returns an attribute KeyValue conforming to the
// "feature_flag.set.id" semantic conventions. It represents the identifier of
// the [flag set] to which the feature flag belongs.
//
// [flag set]: https://openfeature.dev/specification/glossary/#flag-set
export function feature_flag_set_id(val: string) -> attribute::KeyValue {
    return FEATURE_FLAG_SET_ID_KEY.string(val)
}

// FeatureFlagVersion returns an attribute KeyValue conforming to the
// "feature_flag.version" semantic conventions. It represents the version of the
// ruleset used during the evaluation. This may be any stable value which
// uniquely identifies the ruleset.
export function feature_flag_version(val: string) -> attribute::KeyValue {
    return FEATURE_FLAG_VERSION_KEY.string(val)
}

// Enum values for feature_flag.result.reason
// The resolved value is static (no dynamic evaluation).
// Stability: release_candidate
export let feature_flag_result_reason_static = FEATURE_FLAG_RESULT_REASON_KEY.string("static")
// The resolved value fell back to a pre-configured value (no dynamic evaluation
// occurred or dynamic evaluation yielded no result).
// Stability: release_candidate
export let feature_flag_result_reason_default = FEATURE_FLAG_RESULT_REASON_KEY.string("default")
// The resolved value was the result of a dynamic evaluation, such as a rule or
// specific user-targeting.
// Stability: release_candidate
export let feature_flag_result_reason_targeting_match = FEATURE_FLAG_RESULT_REASON_KEY.string("targeting_match")
// The resolved value was the result of pseudorandom assignment.
// Stability: release_candidate
export let feature_flag_result_reason_split = FEATURE_FLAG_RESULT_REASON_KEY.string("split")
// The resolved value was retrieved from cache.
// Stability: release_candidate
export let feature_flag_result_reason_cached = FEATURE_FLAG_RESULT_REASON_KEY.string("cached")
// The resolved value was the result of the flag being disabled in the
// management system.
// Stability: release_candidate
export let feature_flag_result_reason_disabled = FEATURE_FLAG_RESULT_REASON_KEY.string("disabled")
// The reason for the resolved value could not be determined.
// Stability: release_candidate
export let feature_flag_result_reason_unknown = FEATURE_FLAG_RESULT_REASON_KEY.string("unknown")
// The resolved value is non-authoritative or possibly out of date
// Stability: release_candidate
export let feature_flag_result_reason_stale = FEATURE_FLAG_RESULT_REASON_KEY.string("stale")
// The resolved value was the result of an error.
// Stability: release_candidate
export let feature_flag_result_reason_error = FEATURE_FLAG_RESULT_REASON_KEY.string("error")

// Namespace: file
// FileAccessedKey is the attribute Key conforming to the "file.accessed"
// semantic conventions. It represents the time when the file was last accessed,
// in ISO 8601 format.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021-01-01T12:00:00Z"
// Note: This attribute might not be supported by some file systems — NFS,
// FAT32, in embedded OS, etc.
export const FILE_ACCESSED_KEY = ("file.accessed" as attribute::Key)
// FileAttributesKey is the attribute Key conforming to the "file.attributes"
// semantic conventions. It represents the array of file attributes.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "readonly", "hidden"
// Note: Attributes names depend on the OS or file system. Here’s a
// non-exhaustive list of values expected for this attribute: `archive`,
// `compressed`, `directory`, `encrypted`, `execute`, `hidden`, `immutable`,
// `journaled`, `read`, `readonly`, `symbolic link`, `system`, `temporary`,
// `write`.
export const FILE_ATTRIBUTES_KEY = ("file.attributes" as attribute::Key)
// FileChangedKey is the attribute Key conforming to the "file.changed" semantic
// conventions. It represents the time when the file attributes or metadata was
// last changed, in ISO 8601 format.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021-01-01T12:00:00Z"
// Note: `file.changed` captures the time when any of the file's properties or
// attributes (including the content) are changed, while `file.modified`
// captures the timestamp when the file content is modified.
export const FILE_CHANGED_KEY = ("file.changed" as attribute::Key)
// FileCreatedKey is the attribute Key conforming to the "file.created" semantic
// conventions. It represents the time when the file was created, in ISO 8601
// format.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021-01-01T12:00:00Z"
// Note: This attribute might not be supported by some file systems — NFS,
// FAT32, in embedded OS, etc.
export const FILE_CREATED_KEY = ("file.created" as attribute::Key)
// FileDirectoryKey is the attribute Key conforming to the "file.directory"
// semantic conventions. It represents the directory where the file is located.
// It should include the drive letter, when appropriate.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/home/user", "C:\Program Files\MyApp"
export const FILE_DIRECTORY_KEY = ("file.directory" as attribute::Key)
// FileExtensionKey is the attribute Key conforming to the "file.extension"
// semantic conventions. It represents the file extension, excluding the leading
// dot.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "png", "gz"
// Note: When the file name has multiple extensions (example.tar.gz), only the
// last one should be captured ("gz", not "tar.gz").
export const FILE_EXTENSION_KEY = ("file.extension" as attribute::Key)
// FileForkNameKey is the attribute Key conforming to the "file.fork_name"
// semantic conventions. It represents the name of the fork. A fork is
// additional data associated with a filesystem object.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Zone.Identifier"
// Note: On Linux, a resource fork is used to store additional data with a
// filesystem object. A file always has at least one fork for the data portion,
// and additional forks may exist.
// On NTFS, this is analogous to an Alternate Data Stream (ADS), and the default
// data stream for a file is just called $DATA. Zone.Identifier is commonly used
// by Windows to track contents downloaded from the Internet. An ADS is
// typically of the form: C:\path\to\filename.extension:some_fork_name, and
// some_fork_name is the value that should populate `fork_name`.
// `filename.extension` should populate `file.name`, and `extension` should
// populate `file.extension`. The full path, `file.path`, will include the fork
// name.
export const FILE_FORK_NAME_KEY = ("file.fork_name" as attribute::Key)
// FileGroupIDKey is the attribute Key conforming to the "file.group.id"
// semantic conventions. It represents the primary Group ID (GID) of the file.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1000"
export const FILE_GROUP_ID_KEY = ("file.group.id" as attribute::Key)
// FileGroupNameKey is the attribute Key conforming to the "file.group.name"
// semantic conventions. It represents the primary group name of the file.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "users"
export const FILE_GROUP_NAME_KEY = ("file.group.name" as attribute::Key)
// FileInodeKey is the attribute Key conforming to the "file.inode" semantic
// conventions. It represents the inode representing the file in the filesystem.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "256383"
export const FILE_INODE_KEY = ("file.inode" as attribute::Key)
// FileModeKey is the attribute Key conforming to the "file.mode" semantic
// conventions. It represents the mode of the file in octal representation.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0640"
export const FILE_MODE_KEY = ("file.mode" as attribute::Key)
// FileModifiedKey is the attribute Key conforming to the "file.modified"
// semantic conventions. It represents the time when the file content was last
// modified, in ISO 8601 format.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021-01-01T12:00:00Z"
export const FILE_MODIFIED_KEY = ("file.modified" as attribute::Key)
// FileNameKey is the attribute Key conforming to the "file.name" semantic
// conventions. It represents the name of the file including the extension,
// without the directory.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "example.png"
export const FILE_NAME_KEY = ("file.name" as attribute::Key)
// FileOwnerIDKey is the attribute Key conforming to the "file.owner.id"
// semantic conventions. It represents the user ID (UID) or security identifier
// (SID) of the file owner.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1000"
export const FILE_OWNER_ID_KEY = ("file.owner.id" as attribute::Key)
// FileOwnerNameKey is the attribute Key conforming to the "file.owner.name"
// semantic conventions. It represents the username of the file owner.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "root"
export const FILE_OWNER_NAME_KEY = ("file.owner.name" as attribute::Key)
// FilePathKey is the attribute Key conforming to the "file.path" semantic
// conventions. It represents the full path to the file, including the file
// name. It should include the drive letter, when appropriate.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/home/alice/example.png", "C:\Program Files\MyApp\myapp.exe"
export const FILE_PATH_KEY = ("file.path" as attribute::Key)
// FileSizeKey is the attribute Key conforming to the "file.size" semantic
// conventions. It represents the file size in bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const FILE_SIZE_KEY = ("file.size" as attribute::Key)
// FileSymbolicLinkTargetPathKey is the attribute Key conforming to the
// "file.symbolic_link.target_path" semantic conventions. It represents the path
// to the target of a symbolic link.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/usr/bin/python3"
// Note: This attribute is only applicable to symbolic links.
export const FILE_SYMBOLIC_LINK_TARGET_PATH_KEY = ("file.symbolic_link.target_path" as attribute::Key)

// FileAccessed returns an attribute KeyValue conforming to the "file.accessed"
// semantic conventions. It represents the time when the file was last accessed,
// in ISO 8601 format.
export function file_accessed(val: string) -> attribute::KeyValue {
    return FILE_ACCESSED_KEY.string(val)
}

// FileAttributes returns an attribute KeyValue conforming to the
// "file.attributes" semantic conventions. It represents the array of file
// attributes.
export function file_attributes(val: [string]...) -> attribute::KeyValue {
    return FILE_ATTRIBUTES_KEY.string_slice(val)
}

// FileChanged returns an attribute KeyValue conforming to the "file.changed"
// semantic conventions. It represents the time when the file attributes or
// metadata was last changed, in ISO 8601 format.
export function file_changed(val: string) -> attribute::KeyValue {
    return FILE_CHANGED_KEY.string(val)
}

// FileCreated returns an attribute KeyValue conforming to the "file.created"
// semantic conventions. It represents the time when the file was created, in ISO
// 8601 format.
export function file_created(val: string) -> attribute::KeyValue {
    return FILE_CREATED_KEY.string(val)
}

// FileDirectory returns an attribute KeyValue conforming to the "file.directory"
// semantic conventions. It represents the directory where the file is located.
// It should include the drive letter, when appropriate.
export function file_directory(val: string) -> attribute::KeyValue {
    return FILE_DIRECTORY_KEY.string(val)
}

// FileExtension returns an attribute KeyValue conforming to the "file.extension"
// semantic conventions. It represents the file extension, excluding the leading
// dot.
export function file_extension(val: string) -> attribute::KeyValue {
    return FILE_EXTENSION_KEY.string(val)
}

// FileForkName returns an attribute KeyValue conforming to the "file.fork_name"
// semantic conventions. It represents the name of the fork. A fork is additional
// data associated with a filesystem object.
export function file_fork_name(val: string) -> attribute::KeyValue {
    return FILE_FORK_NAME_KEY.string(val)
}

// FileGroupID returns an attribute KeyValue conforming to the "file.group.id"
// semantic conventions. It represents the primary Group ID (GID) of the file.
export function file_group_id(val: string) -> attribute::KeyValue {
    return FILE_GROUP_ID_KEY.string(val)
}

// FileGroupName returns an attribute KeyValue conforming to the
// "file.group.name" semantic conventions. It represents the primary group name
// of the file.
export function file_group_name(val: string) -> attribute::KeyValue {
    return FILE_GROUP_NAME_KEY.string(val)
}

// FileInode returns an attribute KeyValue conforming to the "file.inode"
// semantic conventions. It represents the inode representing the file in the
// filesystem.
export function file_inode(val: string) -> attribute::KeyValue {
    return FILE_INODE_KEY.string(val)
}

// FileMode returns an attribute KeyValue conforming to the "file.mode" semantic
// conventions. It represents the mode of the file in octal representation.
export function file_mode(val: string) -> attribute::KeyValue {
    return FILE_MODE_KEY.string(val)
}

// FileModified returns an attribute KeyValue conforming to the "file.modified"
// semantic conventions. It represents the time when the file content was last
// modified, in ISO 8601 format.
export function file_modified(val: string) -> attribute::KeyValue {
    return FILE_MODIFIED_KEY.string(val)
}

// FileName returns an attribute KeyValue conforming to the "file.name" semantic
// conventions. It represents the name of the file including the extension,
// without the directory.
export function file_name(val: string) -> attribute::KeyValue {
    return FILE_NAME_KEY.string(val)
}

// FileOwnerID returns an attribute KeyValue conforming to the "file.owner.id"
// semantic conventions. It represents the user ID (UID) or security identifier
// (SID) of the file owner.
export function file_owner_id(val: string) -> attribute::KeyValue {
    return FILE_OWNER_ID_KEY.string(val)
}

// FileOwnerName returns an attribute KeyValue conforming to the
// "file.owner.name" semantic conventions. It represents the username of the file
// owner.
export function file_owner_name(val: string) -> attribute::KeyValue {
    return FILE_OWNER_NAME_KEY.string(val)
}

// FilePath returns an attribute KeyValue conforming to the "file.path" semantic
// conventions. It represents the full path to the file, including the file name.
// It should include the drive letter, when appropriate.
export function file_path(val: string) -> attribute::KeyValue {
    return FILE_PATH_KEY.string(val)
}

// FileSize returns an attribute KeyValue conforming to the "file.size" semantic
// conventions. It represents the file size in bytes.
export function file_size(val: integer) -> attribute::KeyValue {
    return FILE_SIZE_KEY.int(val)
}

// FileSymbolicLinkTargetPath returns an attribute KeyValue conforming to the
// "file.symbolic_link.target_path" semantic conventions. It represents the path
// to the target of a symbolic link.
export function file_symbolic_link_target_path(val: string) -> attribute::KeyValue {
    return FILE_SYMBOLIC_LINK_TARGET_PATH_KEY.string(val)
}

// Namespace: gcp
// GCPAppHubApplicationContainerKey is the attribute Key conforming to the
// "gcp.apphub.application.container" semantic conventions. It represents the
// container within GCP where the AppHub application is defined.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "projects/my-container-project"
export const GCP_APP_HUB_APPLICATION_CONTAINER_KEY = ("gcp.apphub.application.container" as attribute::Key)
// GCPAppHubApplicationIDKey is the attribute Key conforming to the
// "gcp.apphub.application.id" semantic conventions. It represents the name of
// the application as configured in AppHub.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-application"
export const GCP_APP_HUB_APPLICATION_ID_KEY = ("gcp.apphub.application.id" as attribute::Key)
// GCPAppHubApplicationLocationKey is the attribute Key conforming to the
// "gcp.apphub.application.location" semantic conventions. It represents the GCP
// zone or region where the application is defined.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "us-central1"
export const GCP_APP_HUB_APPLICATION_LOCATION_KEY = ("gcp.apphub.application.location" as attribute::Key)
// GCPAppHubServiceCriticalityTypeKey is the attribute Key conforming to the
// "gcp.apphub.service.criticality_type" semantic conventions. It represents the
// criticality of a service indicates its importance to the business.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: [See AppHub type enum]
//
// [See AppHub type enum]: https://cloud.google.com/app-hub/docs/reference/rest/v1/Attributes#type
export const GCP_APP_HUB_SERVICE_CRITICALITY_TYPE_KEY = ("gcp.apphub.service.criticality_type" as attribute::Key)
// GCPAppHubServiceEnvironmentTypeKey is the attribute Key conforming to the
// "gcp.apphub.service.environment_type" semantic conventions. It represents the
// environment of a service is the stage of a software lifecycle.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: [See AppHub environment type]
//
// [See AppHub environment type]: https://cloud.google.com/app-hub/docs/reference/rest/v1/Attributes#type_1
export const GCP_APP_HUB_SERVICE_ENVIRONMENT_TYPE_KEY = ("gcp.apphub.service.environment_type" as attribute::Key)
// GCPAppHubServiceIDKey is the attribute Key conforming to the
// "gcp.apphub.service.id" semantic conventions. It represents the name of the
// service as configured in AppHub.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-service"
export const GCP_APP_HUB_SERVICE_ID_KEY = ("gcp.apphub.service.id" as attribute::Key)
// GCPAppHubWorkloadCriticalityTypeKey is the attribute Key conforming to the
// "gcp.apphub.workload.criticality_type" semantic conventions. It represents
// the criticality of a workload indicates its importance to the business.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: [See AppHub type enum]
//
// [See AppHub type enum]: https://cloud.google.com/app-hub/docs/reference/rest/v1/Attributes#type
export const GCP_APP_HUB_WORKLOAD_CRITICALITY_TYPE_KEY = ("gcp.apphub.workload.criticality_type" as attribute::Key)
// GCPAppHubWorkloadEnvironmentTypeKey is the attribute Key conforming to the
// "gcp.apphub.workload.environment_type" semantic conventions. It represents
// the environment of a workload is the stage of a software lifecycle.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: [See AppHub environment type]
//
// [See AppHub environment type]: https://cloud.google.com/app-hub/docs/reference/rest/v1/Attributes#type_1
export const GCP_APP_HUB_WORKLOAD_ENVIRONMENT_TYPE_KEY = ("gcp.apphub.workload.environment_type" as attribute::Key)
// GCPAppHubWorkloadIDKey is the attribute Key conforming to the
// "gcp.apphub.workload.id" semantic conventions. It represents the name of the
// workload as configured in AppHub.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-workload"
export const GCP_APP_HUB_WORKLOAD_ID_KEY = ("gcp.apphub.workload.id" as attribute::Key)
// GCPClientServiceKey is the attribute Key conforming to the
// "gcp.client.service" semantic conventions. It represents the identifies the
// Google Cloud service for which the official client library is intended.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "appengine", "run", "firestore", "alloydb", "spanner"
// Note: Intended to be a stable identifier for Google Cloud client libraries
// that is uniform across implementation languages. The value should be derived
// from the canonical service domain for the service; for example,
// 'foo.googleapis.com' should result in a value of 'foo'.
export const GCP_CLIENT_SERVICE_KEY = ("gcp.client.service" as attribute::Key)
// GCPCloudRunJobExecutionKey is the attribute Key conforming to the
// "gcp.cloud_run.job.execution" semantic conventions. It represents the name of
// the Cloud Run [execution] being run for the Job, as set by the
// [`CLOUD_RUN_EXECUTION`] environment variable.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "job-name-xxxx", "sample-job-mdw84"
//
// [execution]: https://cloud.google.com/run/docs/managing/job-executions
// [`CLOUD_RUN_EXECUTION`]: https://cloud.google.com/run/docs/container-contract#jobs-env-vars
export const GCP_CLOUD_RUN_JOB_EXECUTION_KEY = ("gcp.cloud_run.job.execution" as attribute::Key)
// GCPCloudRunJobTaskIndexKey is the attribute Key conforming to the
// "gcp.cloud_run.job.task_index" semantic conventions. It represents the index
// for a task within an execution as provided by the [`CLOUD_RUN_TASK_INDEX`]
// environment variable.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0, 1
//
// [`CLOUD_RUN_TASK_INDEX`]: https://cloud.google.com/run/docs/container-contract#jobs-env-vars
export const GCP_CLOUD_RUN_JOB_TASK_INDEX_KEY = ("gcp.cloud_run.job.task_index" as attribute::Key)
// GCPGCEInstanceHostnameKey is the attribute Key conforming to the
// "gcp.gce.instance.hostname" semantic conventions. It represents the hostname
// of a GCE instance. This is the full value of the default or [custom hostname]
// .
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-host1234.example.com",
// "sample-vm.us-west1-b.c.my-project.internal"
//
// [custom hostname]: https://cloud.google.com/compute/docs/instances/custom-hostname-vm
export const GCPGCE_INSTANCE_HOSTNAME_KEY = ("gcp.gce.instance.hostname" as attribute::Key)
// GCPGCEInstanceNameKey is the attribute Key conforming to the
// "gcp.gce.instance.name" semantic conventions. It represents the instance name
// of a GCE instance. This is the value provided by `host.name`, the visible
// name of the instance in the Cloud Console UI, and the prefix for the default
// hostname of the instance as defined by the [default internal DNS name].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "instance-1", "my-vm-name"
//
// [default internal DNS name]: https://cloud.google.com/compute/docs/internal-dns#instance-fully-qualified-domain-names
export const GCPGCE_INSTANCE_NAME_KEY = ("gcp.gce.instance.name" as attribute::Key)

// GCPAppHubApplicationContainer returns an attribute KeyValue conforming to the
// "gcp.apphub.application.container" semantic conventions. It represents the
// container within GCP where the AppHub application is defined.
export function gcp_app_hub_application_container(val: string) -> attribute::KeyValue {
    return GCP_APP_HUB_APPLICATION_CONTAINER_KEY.string(val)
}

// GCPAppHubApplicationID returns an attribute KeyValue conforming to the
// "gcp.apphub.application.id" semantic conventions. It represents the name of
// the application as configured in AppHub.
export function gcp_app_hub_application_id(val: string) -> attribute::KeyValue {
    return GCP_APP_HUB_APPLICATION_ID_KEY.string(val)
}

// GCPAppHubApplicationLocation returns an attribute KeyValue conforming to the
// "gcp.apphub.application.location" semantic conventions. It represents the GCP
// zone or region where the application is defined.
export function gcp_app_hub_application_location(val: string) -> attribute::KeyValue {
    return GCP_APP_HUB_APPLICATION_LOCATION_KEY.string(val)
}

// GCPAppHubServiceID returns an attribute KeyValue conforming to the
// "gcp.apphub.service.id" semantic conventions. It represents the name of the
// service as configured in AppHub.
export function gcp_app_hub_service_id(val: string) -> attribute::KeyValue {
    return GCP_APP_HUB_SERVICE_ID_KEY.string(val)
}

// GCPAppHubWorkloadID returns an attribute KeyValue conforming to the
// "gcp.apphub.workload.id" semantic conventions. It represents the name of the
// workload as configured in AppHub.
export function gcp_app_hub_workload_id(val: string) -> attribute::KeyValue {
    return GCP_APP_HUB_WORKLOAD_ID_KEY.string(val)
}

// GCPClientService returns an attribute KeyValue conforming to the
// "gcp.client.service" semantic conventions. It represents the identifies the
// Google Cloud service for which the official client library is intended.
export function gcp_client_service(val: string) -> attribute::KeyValue {
    return GCP_CLIENT_SERVICE_KEY.string(val)
}

// GCPCloudRunJobExecution returns an attribute KeyValue conforming to the
// "gcp.cloud_run.job.execution" semantic conventions. It represents the name of
// the Cloud Run [execution] being run for the Job, as set by the
// [`CLOUD_RUN_EXECUTION`] environment variable.
//
// [execution]: https://cloud.google.com/run/docs/managing/job-executions
// [`CLOUD_RUN_EXECUTION`]: https://cloud.google.com/run/docs/container-contract#jobs-env-vars
export function gcp_cloud_run_job_execution(val: string) -> attribute::KeyValue {
    return GCP_CLOUD_RUN_JOB_EXECUTION_KEY.string(val)
}

// GCPCloudRunJobTaskIndex returns an attribute KeyValue conforming to the
// "gcp.cloud_run.job.task_index" semantic conventions. It represents the index
// for a task within an execution as provided by the [`CLOUD_RUN_TASK_INDEX`]
// environment variable.
//
// [`CLOUD_RUN_TASK_INDEX`]: https://cloud.google.com/run/docs/container-contract#jobs-env-vars
export function gcp_cloud_run_job_task_index(val: integer) -> attribute::KeyValue {
    return GCP_CLOUD_RUN_JOB_TASK_INDEX_KEY.int(val)
}

// GCPGCEInstanceHostname returns an attribute KeyValue conforming to the
// "gcp.gce.instance.hostname" semantic conventions. It represents the hostname
// of a GCE instance. This is the full value of the default or [custom hostname]
// .
//
// [custom hostname]: https://cloud.google.com/compute/docs/instances/custom-hostname-vm
export function gcpgce_instance_hostname(val: string) -> attribute::KeyValue {
    return GCPGCE_INSTANCE_HOSTNAME_KEY.string(val)
}

// GCPGCEInstanceName returns an attribute KeyValue conforming to the
// "gcp.gce.instance.name" semantic conventions. It represents the instance name
// of a GCE instance. This is the value provided by `host.name`, the visible name
// of the instance in the Cloud Console UI, and the prefix for the default
// hostname of the instance as defined by the [default internal DNS name].
//
// [default internal DNS name]: https://cloud.google.com/compute/docs/internal-dns#instance-fully-qualified-domain-names
export function gcpgce_instance_name(val: string) -> attribute::KeyValue {
    return GCPGCE_INSTANCE_NAME_KEY.string(val)
}

// Enum values for gcp.apphub.service.criticality_type
// Mission critical service.
// Stability: development
export let gcp_app_hub_service_criticality_type_mission_critical = GCP_APP_HUB_SERVICE_CRITICALITY_TYPE_KEY.string("MISSION_CRITICAL")
// High impact.
// Stability: development
export let gcp_app_hub_service_criticality_type_high = GCP_APP_HUB_SERVICE_CRITICALITY_TYPE_KEY.string("HIGH")
// Medium impact.
// Stability: development
export let gcp_app_hub_service_criticality_type_medium = GCP_APP_HUB_SERVICE_CRITICALITY_TYPE_KEY.string("MEDIUM")
// Low impact.
// Stability: development
export let gcp_app_hub_service_criticality_type_low = GCP_APP_HUB_SERVICE_CRITICALITY_TYPE_KEY.string("LOW")

// Enum values for gcp.apphub.service.environment_type
// Production environment.
// Stability: development
export let gcp_app_hub_service_environment_type_production = GCP_APP_HUB_SERVICE_ENVIRONMENT_TYPE_KEY.string("PRODUCTION")
// Staging environment.
// Stability: development
export let gcp_app_hub_service_environment_type_staging = GCP_APP_HUB_SERVICE_ENVIRONMENT_TYPE_KEY.string("STAGING")
// Test environment.
// Stability: development
export let gcp_app_hub_service_environment_type_test = GCP_APP_HUB_SERVICE_ENVIRONMENT_TYPE_KEY.string("TEST")
// Development environment.
// Stability: development
export let gcp_app_hub_service_environment_type_development = GCP_APP_HUB_SERVICE_ENVIRONMENT_TYPE_KEY.string("DEVELOPMENT")

// Enum values for gcp.apphub.workload.criticality_type
// Mission critical service.
// Stability: development
export let gcp_app_hub_workload_criticality_type_mission_critical = GCP_APP_HUB_WORKLOAD_CRITICALITY_TYPE_KEY.string("MISSION_CRITICAL")
// High impact.
// Stability: development
export let gcp_app_hub_workload_criticality_type_high = GCP_APP_HUB_WORKLOAD_CRITICALITY_TYPE_KEY.string("HIGH")
// Medium impact.
// Stability: development
export let gcp_app_hub_workload_criticality_type_medium = GCP_APP_HUB_WORKLOAD_CRITICALITY_TYPE_KEY.string("MEDIUM")
// Low impact.
// Stability: development
export let gcp_app_hub_workload_criticality_type_low = GCP_APP_HUB_WORKLOAD_CRITICALITY_TYPE_KEY.string("LOW")

// Enum values for gcp.apphub.workload.environment_type
// Production environment.
// Stability: development
export let gcp_app_hub_workload_environment_type_production = GCP_APP_HUB_WORKLOAD_ENVIRONMENT_TYPE_KEY.string("PRODUCTION")
// Staging environment.
// Stability: development
export let gcp_app_hub_workload_environment_type_staging = GCP_APP_HUB_WORKLOAD_ENVIRONMENT_TYPE_KEY.string("STAGING")
// Test environment.
// Stability: development
export let gcp_app_hub_workload_environment_type_test = GCP_APP_HUB_WORKLOAD_ENVIRONMENT_TYPE_KEY.string("TEST")
// Development environment.
// Stability: development
export let gcp_app_hub_workload_environment_type_development = GCP_APP_HUB_WORKLOAD_ENVIRONMENT_TYPE_KEY.string("DEVELOPMENT")

// Namespace: gen_ai
// GenAIAgentDescriptionKey is the attribute Key conforming to the
// "gen_ai.agent.description" semantic conventions. It represents the free-form
// description of the GenAI agent provided by the application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Helps with math problems", "Generates fiction stories"
export const GEN_AI_AGENT_DESCRIPTION_KEY = ("gen_ai.agent.description" as attribute::Key)
// GenAIAgentIDKey is the attribute Key conforming to the "gen_ai.agent.id"
// semantic conventions. It represents the unique identifier of the GenAI agent.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "asst_5j66UpCpwteGg4YSxUnt7lPY"
export const GEN_AI_AGENT_ID_KEY = ("gen_ai.agent.id" as attribute::Key)
// GenAIAgentNameKey is the attribute Key conforming to the "gen_ai.agent.name"
// semantic conventions. It represents the human-readable name of the GenAI
// agent provided by the application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Math Tutor", "Fiction Writer"
export const GEN_AI_AGENT_NAME_KEY = ("gen_ai.agent.name" as attribute::Key)
// GenAIConversationIDKey is the attribute Key conforming to the
// "gen_ai.conversation.id" semantic conventions. It represents the unique
// identifier for a conversation (session, thread), used to store and correlate
// messages within this conversation.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "conv_5j66UpCpwteGg4YSxUnt7lPY"
export const GEN_AI_CONVERSATION_ID_KEY = ("gen_ai.conversation.id" as attribute::Key)
// GenAIDataSourceIDKey is the attribute Key conforming to the
// "gen_ai.data_source.id" semantic conventions. It represents the data source
// identifier.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "H7STPQYOND"
// Note: Data sources are used by AI agents and RAG applications to store
// grounding data. A data source may be an external database, object store,
// document collection, website, or any other storage system used by the GenAI
// agent or application. The `gen_ai.data_source.id` SHOULD match the identifier
// used by the GenAI system rather than a name specific to the external storage,
// such as a database or object store. Semantic conventions referencing
// `gen_ai.data_source.id` MAY also leverage additional attributes, such as
// `db.*`, to further identify and describe the data source.
export const GEN_AI_DATA_SOURCE_ID_KEY = ("gen_ai.data_source.id" as attribute::Key)
// GenAIInputMessagesKey is the attribute Key conforming to the
// "gen_ai.input.messages" semantic conventions. It represents the chat history
// provided to the model as an input.
//
// Type: any
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "[\n {\n "role": "user",\n "parts": [\n {\n "type": "text",\n
// "content": "Weather in Paris?"\n }\n ]\n },\n {\n "role": "assistant",\n
// "parts": [\n {\n "type": "tool_call",\n "id":
// "call_VSPygqKTWdrhaFErNvMV18Yl",\n "name": "get_weather",\n "arguments": {\n
// "location": "Paris"\n }\n }\n ]\n },\n {\n "role": "tool",\n "parts": [\n {\n
// "type": "tool_call_response",\n "id": " call_VSPygqKTWdrhaFErNvMV18Yl",\n
// "result": "rainy, 57°F"\n }\n ]\n }\n]\n"
// Note: Instrumentations MUST follow [Input messages JSON schema].
// When the attribute is recorded on events, it MUST be recorded in structured
// form. When recorded on spans, it MAY be recorded as a JSON string if
// structured
// format is not supported and SHOULD be recorded in structured form otherwise.
//
// Messages MUST be provided in the order they were sent to the model.
// Instrumentations MAY provide a way for users to filter or truncate
// input messages.
//
// > [!Warning]
// > This attribute is likely to contain sensitive information including
// > user/PII data.
//
// See [Recording content on attributes]
// section for more details.
//
// [Input messages JSON schema]: /docs/gen-ai/gen-ai-input-messages.json
// [Recording content on attributes]: /docs/gen-ai/gen-ai-spans.md#recording-content-on-attributes
export const GEN_AI_INPUT_MESSAGES_KEY = ("gen_ai.input.messages" as attribute::Key)
// GenAIOperationNameKey is the attribute Key conforming to the
// "gen_ai.operation.name" semantic conventions. It represents the name of the
// operation being performed.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: If one of the predefined values applies, but specific system uses a
// different name it's RECOMMENDED to document it in the semantic conventions
// for specific GenAI system and use system-specific name in the
// instrumentation. If a different name is not documented, instrumentation
// libraries SHOULD use applicable predefined value.
export const GEN_AI_OPERATION_NAME_KEY = ("gen_ai.operation.name" as attribute::Key)
// GenAIOutputMessagesKey is the attribute Key conforming to the
// "gen_ai.output.messages" semantic conventions. It represents the messages
// returned by the model where each message represents a specific model response
// (choice, candidate).
//
// Type: any
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "[\n {\n "role": "assistant",\n "parts": [\n {\n "type": "text",\n
// "content": "The weather in Paris is currently rainy with a temperature of
// 57°F."\n }\n ],\n "finish_reason": "stop"\n }\n]\n"
// Note: Instrumentations MUST follow [Output messages JSON schema]
//
// Each message represents a single output choice/candidate generated by
// the model. Each message corresponds to exactly one generation
// (choice/candidate) and vice versa - one choice cannot be split across
// multiple messages or one message cannot contain parts from multiple choices.
//
// When the attribute is recorded on events, it MUST be recorded in structured
// form. When recorded on spans, it MAY be recorded as a JSON string if
// structured
// format is not supported and SHOULD be recorded in structured form otherwise.
//
// Instrumentations MAY provide a way for users to filter or truncate
// output messages.
//
// > [!Warning]
// > This attribute is likely to contain sensitive information including
// > user/PII data.
//
// See [Recording content on attributes]
// section for more details.
//
// [Output messages JSON schema]: /docs/gen-ai/gen-ai-output-messages.json
// [Recording content on attributes]: /docs/gen-ai/gen-ai-spans.md#recording-content-on-attributes
export const GEN_AI_OUTPUT_MESSAGES_KEY = ("gen_ai.output.messages" as attribute::Key)
// GenAIOutputTypeKey is the attribute Key conforming to the
// "gen_ai.output.type" semantic conventions. It represents the represents the
// content type requested by the client.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: This attribute SHOULD be used when the client requests output of a
// specific type. The model may return zero or more outputs of this type.
// This attribute specifies the output modality and not the actual output
// format. For example, if an image is requested, the actual output could be a
// URL pointing to an image file.
// Additional output format details may be recorded in the future in the
// `gen_ai.output.{type}.*` attributes.
export const GEN_AI_OUTPUT_TYPE_KEY = ("gen_ai.output.type" as attribute::Key)
// GenAIProviderNameKey is the attribute Key conforming to the
// "gen_ai.provider.name" semantic conventions. It represents the Generative AI
// provider as identified by the client or server instrumentation.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: The attribute SHOULD be set based on the instrumentation's best
// knowledge and may differ from the actual model provider.
//
// Multiple providers, including Azure OpenAI, Gemini, and AI hosting platforms
// are accessible using the OpenAI REST API and corresponding client libraries,
// but may proxy or host models from different providers.
//
// The `gen_ai.request.model`, `gen_ai.response.model`, and `server.address`
// attributes may help identify the actual system in use.
//
// The `gen_ai.provider.name` attribute acts as a discriminator that
// identifies the GenAI telemetry format flavor specific to that provider
// within GenAI semantic conventions.
// It SHOULD be set consistently with provider-specific attributes and signals.
// For example, GenAI spans, metrics, and events related to AWS Bedrock
// should have the `gen_ai.provider.name` set to `aws.bedrock` and include
// applicable `aws.bedrock.*` attributes and are not expected to include
// `openai.*` attributes.
export const GEN_AI_PROVIDER_NAME_KEY = ("gen_ai.provider.name" as attribute::Key)
// GenAIRequestChoiceCountKey is the attribute Key conforming to the
// "gen_ai.request.choice.count" semantic conventions. It represents the target
// number of candidate completions to return.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 3
export const GEN_AI_REQUEST_CHOICE_COUNT_KEY = ("gen_ai.request.choice.count" as attribute::Key)
// GenAIRequestEncodingFormatsKey is the attribute Key conforming to the
// "gen_ai.request.encoding_formats" semantic conventions. It represents the
// encoding formats requested in an embeddings operation, if specified.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "base64"], ["float", "binary"
// Note: In some GenAI systems the encoding formats are called embedding types.
// Also, some GenAI systems only accept a single format per request.
export const GEN_AI_REQUEST_ENCODING_FORMATS_KEY = ("gen_ai.request.encoding_formats" as attribute::Key)
// GenAIRequestFrequencyPenaltyKey is the attribute Key conforming to the
// "gen_ai.request.frequency_penalty" semantic conventions. It represents the
// frequency penalty setting for the GenAI request.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0.1
export const GEN_AI_REQUEST_FREQUENCY_PENALTY_KEY = ("gen_ai.request.frequency_penalty" as attribute::Key)
// GenAIRequestMaxTokensKey is the attribute Key conforming to the
// "gen_ai.request.max_tokens" semantic conventions. It represents the maximum
// number of tokens the model generates for a request.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 100
export const GEN_AI_REQUEST_MAX_TOKENS_KEY = ("gen_ai.request.max_tokens" as attribute::Key)
// GenAIRequestModelKey is the attribute Key conforming to the
// "gen_ai.request.model" semantic conventions. It represents the name of the
// GenAI model a request is being made to.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: gpt-4
export const GEN_AI_REQUEST_MODEL_KEY = ("gen_ai.request.model" as attribute::Key)
// GenAIRequestPresencePenaltyKey is the attribute Key conforming to the
// "gen_ai.request.presence_penalty" semantic conventions. It represents the
// presence penalty setting for the GenAI request.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0.1
export const GEN_AI_REQUEST_PRESENCE_PENALTY_KEY = ("gen_ai.request.presence_penalty" as attribute::Key)
// GenAIRequestSeedKey is the attribute Key conforming to the
// "gen_ai.request.seed" semantic conventions. It represents the requests with
// same seed value more likely to return same result.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 100
export const GEN_AI_REQUEST_SEED_KEY = ("gen_ai.request.seed" as attribute::Key)
// GenAIRequestStopSequencesKey is the attribute Key conforming to the
// "gen_ai.request.stop_sequences" semantic conventions. It represents the list
// of sequences that the model will use to stop generating further tokens.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "forest", "lived"
export const GEN_AI_REQUEST_STOP_SEQUENCES_KEY = ("gen_ai.request.stop_sequences" as attribute::Key)
// GenAIRequestTemperatureKey is the attribute Key conforming to the
// "gen_ai.request.temperature" semantic conventions. It represents the
// temperature setting for the GenAI request.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0.0
export const GEN_AI_REQUEST_TEMPERATURE_KEY = ("gen_ai.request.temperature" as attribute::Key)
// GenAIRequestTopKKey is the attribute Key conforming to the
// "gen_ai.request.top_k" semantic conventions. It represents the top_k sampling
// setting for the GenAI request.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0
export const GEN_AI_REQUEST_TOP_K_KEY = ("gen_ai.request.top_k" as attribute::Key)
// GenAIRequestTopPKey is the attribute Key conforming to the
// "gen_ai.request.top_p" semantic conventions. It represents the top_p sampling
// setting for the GenAI request.
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1.0
export const GEN_AI_REQUEST_TOP_P_KEY = ("gen_ai.request.top_p" as attribute::Key)
// GenAIResponseFinishReasonsKey is the attribute Key conforming to the
// "gen_ai.response.finish_reasons" semantic conventions. It represents the
// array of reasons the model stopped generating tokens, corresponding to each
// generation received.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "stop"], ["stop", "length"
export const GEN_AI_RESPONSE_FINISH_REASONS_KEY = ("gen_ai.response.finish_reasons" as attribute::Key)
// GenAIResponseIDKey is the attribute Key conforming to the
// "gen_ai.response.id" semantic conventions. It represents the unique
// identifier for the completion.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "chatcmpl-123"
export const GEN_AI_RESPONSE_ID_KEY = ("gen_ai.response.id" as attribute::Key)
// GenAIResponseModelKey is the attribute Key conforming to the
// "gen_ai.response.model" semantic conventions. It represents the name of the
// model that generated the response.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "gpt-4-0613"
export const GEN_AI_RESPONSE_MODEL_KEY = ("gen_ai.response.model" as attribute::Key)
// GenAISystemInstructionsKey is the attribute Key conforming to the
// "gen_ai.system_instructions" semantic conventions. It represents the system
// message or instructions provided to the GenAI model separately from the chat
// history.
//
// Type: any
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "[\n {\n "type": "text",\n "content": "You are an Agent that greet
// users, always use greetings tool to respond"\n }\n]\n", "[\n {\n "type":
// "text",\n "content": "You are a language translator."\n },\n {\n "type":
// "text",\n "content": "Your mission is to translate text in English to
// French."\n }\n]\n"
// Note: This attribute SHOULD be used when the corresponding provider or API
// allows to provide system instructions or messages separately from the
// chat history.
//
// Instructions that are part of the chat history SHOULD be recorded in
// `gen_ai.input.messages` attribute instead.
//
// Instrumentations MUST follow [System instructions JSON schema].
//
// When recorded on spans, it MAY be recorded as a JSON string if structured
// format is not supported and SHOULD be recorded in structured form otherwise.
//
// Instrumentations MAY provide a way for users to filter or truncate
// system instructions.
//
// > [!Warning]
// > This attribute may contain sensitive information.
//
// See [Recording content on attributes]
// section for more details.
//
// [System instructions JSON schema]: /docs/gen-ai/gen-ai-system-instructions.json
// [Recording content on attributes]: /docs/gen-ai/gen-ai-spans.md#recording-content-on-attributes
export const GEN_AI_SYSTEM_INSTRUCTIONS_KEY = ("gen_ai.system_instructions" as attribute::Key)
// GenAITokenTypeKey is the attribute Key conforming to the "gen_ai.token.type"
// semantic conventions. It represents the type of token being counted.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "input", "output"
export const GEN_AI_TOKEN_TYPE_KEY = ("gen_ai.token.type" as attribute::Key)
// GenAIToolCallIDKey is the attribute Key conforming to the
// "gen_ai.tool.call.id" semantic conventions. It represents the tool call
// identifier.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "call_mszuSIzqtI65i1wAUOE8w5H4"
export const GEN_AI_TOOL_CALL_ID_KEY = ("gen_ai.tool.call.id" as attribute::Key)
// GenAIToolDescriptionKey is the attribute Key conforming to the
// "gen_ai.tool.description" semantic conventions. It represents the tool
// description.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Multiply two numbers"
export const GEN_AI_TOOL_DESCRIPTION_KEY = ("gen_ai.tool.description" as attribute::Key)
// GenAIToolNameKey is the attribute Key conforming to the "gen_ai.tool.name"
// semantic conventions. It represents the name of the tool utilized by the
// agent.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Flights"
export const GEN_AI_TOOL_NAME_KEY = ("gen_ai.tool.name" as attribute::Key)
// GenAIToolTypeKey is the attribute Key conforming to the "gen_ai.tool.type"
// semantic conventions. It represents the type of the tool utilized by the
// agent.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "function", "extension", "datastore"
// Note: Extension: A tool executed on the agent-side to directly call external
// APIs, bridging the gap between the agent and real-world systems.
// Agent-side operations involve actions that are performed by the agent on the
// server or within the agent's controlled environment.
// Function: A tool executed on the client-side, where the agent generates
// parameters for a predefined function, and the client executes the logic.
// Client-side operations are actions taken on the user's end or within the
// client application.
// Datastore: A tool used by the agent to access and query structured or
// unstructured external data for retrieval-augmented tasks or knowledge
// updates.
export const GEN_AI_TOOL_TYPE_KEY = ("gen_ai.tool.type" as attribute::Key)
// GenAIUsageInputTokensKey is the attribute Key conforming to the
// "gen_ai.usage.input_tokens" semantic conventions. It represents the number of
// tokens used in the GenAI input (prompt).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 100
export const GEN_AI_USAGE_INPUT_TOKENS_KEY = ("gen_ai.usage.input_tokens" as attribute::Key)
// GenAIUsageOutputTokensKey is the attribute Key conforming to the
// "gen_ai.usage.output_tokens" semantic conventions. It represents the number
// of tokens used in the GenAI response (completion).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 180
export const GEN_AI_USAGE_OUTPUT_TOKENS_KEY = ("gen_ai.usage.output_tokens" as attribute::Key)

// GenAIAgentDescription returns an attribute KeyValue conforming to the
// "gen_ai.agent.description" semantic conventions. It represents the free-form
// description of the GenAI agent provided by the application.
export function gen_ai_agent_description(val: string) -> attribute::KeyValue {
    return GEN_AI_AGENT_DESCRIPTION_KEY.string(val)
}

// GenAIAgentID returns an attribute KeyValue conforming to the "gen_ai.agent.id"
// semantic conventions. It represents the unique identifier of the GenAI agent.
export function gen_ai_agent_id(val: string) -> attribute::KeyValue {
    return GEN_AI_AGENT_ID_KEY.string(val)
}

// GenAIAgentName returns an attribute KeyValue conforming to the
// "gen_ai.agent.name" semantic conventions. It represents the human-readable
// name of the GenAI agent provided by the application.
export function gen_ai_agent_name(val: string) -> attribute::KeyValue {
    return GEN_AI_AGENT_NAME_KEY.string(val)
}

// GenAIConversationID returns an attribute KeyValue conforming to the
// "gen_ai.conversation.id" semantic conventions. It represents the unique
// identifier for a conversation (session, thread), used to store and correlate
// messages within this conversation.
export function gen_ai_conversation_id(val: string) -> attribute::KeyValue {
    return GEN_AI_CONVERSATION_ID_KEY.string(val)
}

// GenAIDataSourceID returns an attribute KeyValue conforming to the
// "gen_ai.data_source.id" semantic conventions. It represents the data source
// identifier.
export function gen_ai_data_source_id(val: string) -> attribute::KeyValue {
    return GEN_AI_DATA_SOURCE_ID_KEY.string(val)
}

// GenAIRequestChoiceCount returns an attribute KeyValue conforming to the
// "gen_ai.request.choice.count" semantic conventions. It represents the target
// number of candidate completions to return.
export function gen_ai_request_choice_count(val: integer) -> attribute::KeyValue {
    return GEN_AI_REQUEST_CHOICE_COUNT_KEY.int(val)
}

// GenAIRequestEncodingFormats returns an attribute KeyValue conforming to the
// "gen_ai.request.encoding_formats" semantic conventions. It represents the
// encoding formats requested in an embeddings operation, if specified.
export function gen_ai_request_encoding_formats(val: [string]...) -> attribute::KeyValue {
    return GEN_AI_REQUEST_ENCODING_FORMATS_KEY.string_slice(val)
}

// GenAIRequestFrequencyPenalty returns an attribute KeyValue conforming to the
// "gen_ai.request.frequency_penalty" semantic conventions. It represents the
// frequency penalty setting for the GenAI request.
export function gen_ai_request_frequency_penalty(val: float) -> attribute::KeyValue {
    return GEN_AI_REQUEST_FREQUENCY_PENALTY_KEY.float64(val)
}

// GenAIRequestMaxTokens returns an attribute KeyValue conforming to the
// "gen_ai.request.max_tokens" semantic conventions. It represents the maximum
// number of tokens the model generates for a request.
export function gen_ai_request_max_tokens(val: integer) -> attribute::KeyValue {
    return GEN_AI_REQUEST_MAX_TOKENS_KEY.int(val)
}

// GenAIRequestModel returns an attribute KeyValue conforming to the
// "gen_ai.request.model" semantic conventions. It represents the name of the
// GenAI model a request is being made to.
export function gen_ai_request_model(val: string) -> attribute::KeyValue {
    return GEN_AI_REQUEST_MODEL_KEY.string(val)
}

// GenAIRequestPresencePenalty returns an attribute KeyValue conforming to the
// "gen_ai.request.presence_penalty" semantic conventions. It represents the
// presence penalty setting for the GenAI request.
export function gen_ai_request_presence_penalty(val: float) -> attribute::KeyValue {
    return GEN_AI_REQUEST_PRESENCE_PENALTY_KEY.float64(val)
}

// GenAIRequestSeed returns an attribute KeyValue conforming to the
// "gen_ai.request.seed" semantic conventions. It represents the requests with
// same seed value more likely to return same result.
export function gen_ai_request_seed(val: integer) -> attribute::KeyValue {
    return GEN_AI_REQUEST_SEED_KEY.int(val)
}

// GenAIRequestStopSequences returns an attribute KeyValue conforming to the
// "gen_ai.request.stop_sequences" semantic conventions. It represents the list
// of sequences that the model will use to stop generating further tokens.
export function gen_ai_request_stop_sequences(val: [string]...) -> attribute::KeyValue {
    return GEN_AI_REQUEST_STOP_SEQUENCES_KEY.string_slice(val)
}

// GenAIRequestTemperature returns an attribute KeyValue conforming to the
// "gen_ai.request.temperature" semantic conventions. It represents the
// temperature setting for the GenAI request.
export function gen_ai_request_temperature(val: float) -> attribute::KeyValue {
    return GEN_AI_REQUEST_TEMPERATURE_KEY.float64(val)
}

// GenAIRequestTopK returns an attribute KeyValue conforming to the
// "gen_ai.request.top_k" semantic conventions. It represents the top_k sampling
// setting for the GenAI request.
export function gen_ai_request_top_k(val: float) -> attribute::KeyValue {
    return GEN_AI_REQUEST_TOP_K_KEY.float64(val)
}

// GenAIRequestTopP returns an attribute KeyValue conforming to the
// "gen_ai.request.top_p" semantic conventions. It represents the top_p sampling
// setting for the GenAI request.
export function gen_ai_request_top_p(val: float) -> attribute::KeyValue {
    return GEN_AI_REQUEST_TOP_P_KEY.float64(val)
}

// GenAIResponseFinishReasons returns an attribute KeyValue conforming to the
// "gen_ai.response.finish_reasons" semantic conventions. It represents the array
// of reasons the model stopped generating tokens, corresponding to each
// generation received.
export function gen_ai_response_finish_reasons(val: [string]...) -> attribute::KeyValue {
    return GEN_AI_RESPONSE_FINISH_REASONS_KEY.string_slice(val)
}

// GenAIResponseID returns an attribute KeyValue conforming to the
// "gen_ai.response.id" semantic conventions. It represents the unique identifier
// for the completion.
export function gen_ai_response_id(val: string) -> attribute::KeyValue {
    return GEN_AI_RESPONSE_ID_KEY.string(val)
}

// GenAIResponseModel returns an attribute KeyValue conforming to the
// "gen_ai.response.model" semantic conventions. It represents the name of the
// model that generated the response.
export function gen_ai_response_model(val: string) -> attribute::KeyValue {
    return GEN_AI_RESPONSE_MODEL_KEY.string(val)
}

// GenAIToolCallID returns an attribute KeyValue conforming to the
// "gen_ai.tool.call.id" semantic conventions. It represents the tool call
// identifier.
export function gen_ai_tool_call_id(val: string) -> attribute::KeyValue {
    return GEN_AI_TOOL_CALL_ID_KEY.string(val)
}

// GenAIToolDescription returns an attribute KeyValue conforming to the
// "gen_ai.tool.description" semantic conventions. It represents the tool
// description.
export function gen_ai_tool_description(val: string) -> attribute::KeyValue {
    return GEN_AI_TOOL_DESCRIPTION_KEY.string(val)
}

// GenAIToolName returns an attribute KeyValue conforming to the
// "gen_ai.tool.name" semantic conventions. It represents the name of the tool
// utilized by the agent.
export function gen_ai_tool_name(val: string) -> attribute::KeyValue {
    return GEN_AI_TOOL_NAME_KEY.string(val)
}

// GenAIToolType returns an attribute KeyValue conforming to the
// "gen_ai.tool.type" semantic conventions. It represents the type of the tool
// utilized by the agent.
export function gen_ai_tool_type(val: string) -> attribute::KeyValue {
    return GEN_AI_TOOL_TYPE_KEY.string(val)
}

// GenAIUsageInputTokens returns an attribute KeyValue conforming to the
// "gen_ai.usage.input_tokens" semantic conventions. It represents the number of
// tokens used in the GenAI input (prompt).
export function gen_ai_usage_input_tokens(val: integer) -> attribute::KeyValue {
    return GEN_AI_USAGE_INPUT_TOKENS_KEY.int(val)
}

// GenAIUsageOutputTokens returns an attribute KeyValue conforming to the
// "gen_ai.usage.output_tokens" semantic conventions. It represents the number of
// tokens used in the GenAI response (completion).
export function gen_ai_usage_output_tokens(val: integer) -> attribute::KeyValue {
    return GEN_AI_USAGE_OUTPUT_TOKENS_KEY.int(val)
}

// Enum values for gen_ai.operation.name
// Chat completion operation such as [OpenAI Chat API]
// Stability: development
//
// [OpenAI Chat API]: https://platform.openai.com/docs/api-reference/chat
export let gen_ai_operation_name_chat = GEN_AI_OPERATION_NAME_KEY.string("chat")
// Multimodal content generation operation such as [Gemini Generate Content]
// Stability: development
//
// [Gemini Generate Content]: https://ai.google.dev/api/generate-content
export let gen_ai_operation_name_generate_content = GEN_AI_OPERATION_NAME_KEY.string("generate_content")
// Text completions operation such as [OpenAI Completions API (Legacy)]
// Stability: development
//
// [OpenAI Completions API (Legacy)]: https://platform.openai.com/docs/api-reference/completions
export let gen_ai_operation_name_text_completion = GEN_AI_OPERATION_NAME_KEY.string("text_completion")
// Embeddings operation such as [OpenAI Create embeddings API]
// Stability: development
//
// [OpenAI Create embeddings API]: https://platform.openai.com/docs/api-reference/embeddings/create
export let gen_ai_operation_name_embeddings = GEN_AI_OPERATION_NAME_KEY.string("embeddings")
// Create GenAI agent
// Stability: development
export let gen_ai_operation_name_create_agent = GEN_AI_OPERATION_NAME_KEY.string("create_agent")
// Invoke GenAI agent
// Stability: development
export let gen_ai_operation_name_invoke_agent = GEN_AI_OPERATION_NAME_KEY.string("invoke_agent")
// Execute a tool
// Stability: development
export let gen_ai_operation_name_execute_tool = GEN_AI_OPERATION_NAME_KEY.string("execute_tool")

// Enum values for gen_ai.output.type
// Plain text
// Stability: development
export let gen_ai_output_type_text = GEN_AI_OUTPUT_TYPE_KEY.string("text")
// JSON object with known or unknown schema
// Stability: development
export let gen_ai_output_type_json = GEN_AI_OUTPUT_TYPE_KEY.string("json")
// Image
// Stability: development
export let gen_ai_output_type_image = GEN_AI_OUTPUT_TYPE_KEY.string("image")
// Speech
// Stability: development
export let gen_ai_output_type_speech = GEN_AI_OUTPUT_TYPE_KEY.string("speech")

// Enum values for gen_ai.provider.name
// [OpenAI]
// Stability: development
//
// [OpenAI]: https://openai.com/
export let gen_ai_provider_name_open_ai = GEN_AI_PROVIDER_NAME_KEY.string("openai")
// Any Google generative AI endpoint
// Stability: development
export let gen_ai_provider_name_gcp_gen_ai = GEN_AI_PROVIDER_NAME_KEY.string("gcp.gen_ai")
// [Vertex AI]
// Stability: development
//
// [Vertex AI]: https://cloud.google.com/vertex-ai
export let gen_ai_provider_name_gcp_vertex_ai = GEN_AI_PROVIDER_NAME_KEY.string("gcp.vertex_ai")
// [Gemini]
// Stability: development
//
// [Gemini]: https://cloud.google.com/products/gemini
export let gen_ai_provider_name_gcp_gemini = GEN_AI_PROVIDER_NAME_KEY.string("gcp.gemini")
// [Anthropic]
// Stability: development
//
// [Anthropic]: https://www.anthropic.com/
export let gen_ai_provider_name_anthropic = GEN_AI_PROVIDER_NAME_KEY.string("anthropic")
// [Cohere]
// Stability: development
//
// [Cohere]: https://cohere.com/
export let gen_ai_provider_name_cohere = GEN_AI_PROVIDER_NAME_KEY.string("cohere")
// Azure AI Inference
// Stability: development
export let gen_ai_provider_name_azure_ai_inference = GEN_AI_PROVIDER_NAME_KEY.string("azure.ai.inference")
// [Azure OpenAI]
// Stability: development
//
// [Azure OpenAI]: https://azure.microsoft.com/products/ai-services/openai-service/
export let gen_ai_provider_name_azure_ai_open_ai = GEN_AI_PROVIDER_NAME_KEY.string("azure.ai.openai")
// [IBM Watsonx AI]
// Stability: development
//
// [IBM Watsonx AI]: https://www.ibm.com/products/watsonx-ai
export let gen_ai_provider_name_ibm_watsonx_ai = GEN_AI_PROVIDER_NAME_KEY.string("ibm.watsonx.ai")
// [AWS Bedrock]
// Stability: development
//
// [AWS Bedrock]: https://aws.amazon.com/bedrock
export let gen_ai_provider_name_aws_bedrock = GEN_AI_PROVIDER_NAME_KEY.string("aws.bedrock")
// [Perplexity]
// Stability: development
//
// [Perplexity]: https://www.perplexity.ai/
export let gen_ai_provider_name_perplexity = GEN_AI_PROVIDER_NAME_KEY.string("perplexity")
// [xAI]
// Stability: development
//
// [xAI]: https://x.ai/
export let gen_ai_provider_name_xai = GEN_AI_PROVIDER_NAME_KEY.string("x_ai")
// [DeepSeek]
// Stability: development
//
// [DeepSeek]: https://www.deepseek.com/
export let gen_ai_provider_name_deepseek = GEN_AI_PROVIDER_NAME_KEY.string("deepseek")
// [Groq]
// Stability: development
//
// [Groq]: https://groq.com/
export let gen_ai_provider_name_groq = GEN_AI_PROVIDER_NAME_KEY.string("groq")
// [Mistral AI]
// Stability: development
//
// [Mistral AI]: https://mistral.ai/
export let gen_ai_provider_name_mistral_ai = GEN_AI_PROVIDER_NAME_KEY.string("mistral_ai")

// Enum values for gen_ai.token.type
// Input tokens (prompt, input, etc.)
// Stability: development
export let gen_ai_token_type_input = GEN_AI_TOKEN_TYPE_KEY.string("input")
// Output tokens (completion, response, etc.)
// Stability: development
export let gen_ai_token_type_output = GEN_AI_TOKEN_TYPE_KEY.string("output")

// Namespace: geo
// GeoContinentCodeKey is the attribute Key conforming to the
// "geo.continent.code" semantic conventions. It represents the two-letter code
// representing continent’s name.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const GEO_CONTINENT_CODE_KEY = ("geo.continent.code" as attribute::Key)
// GeoCountryISOCodeKey is the attribute Key conforming to the
// "geo.country.iso_code" semantic conventions. It represents the two-letter ISO
// Country Code ([ISO 3166-1 alpha2]).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CA"
//
// [ISO 3166-1 alpha2]: https://wikipedia.org/wiki/ISO_3166-1#Codes
export const GEO_COUNTRY_ISO_CODE_KEY = ("geo.country.iso_code" as attribute::Key)
// GeoLocalityNameKey is the attribute Key conforming to the "geo.locality.name"
// semantic conventions. It represents the locality name. Represents the name of
// a city, town, village, or similar populated place.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Montreal", "Berlin"
export const GEO_LOCALITY_NAME_KEY = ("geo.locality.name" as attribute::Key)
// GeoLocationLatKey is the attribute Key conforming to the "geo.location.lat"
// semantic conventions. It represents the latitude of the geo location in
// [WGS84].
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 45.505918
//
// [WGS84]: https://wikipedia.org/wiki/World_Geodetic_System#WGS84
export const GEO_LOCATION_LAT_KEY = ("geo.location.lat" as attribute::Key)
// GeoLocationLonKey is the attribute Key conforming to the "geo.location.lon"
// semantic conventions. It represents the longitude of the geo location in
// [WGS84].
//
// Type: double
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: -73.61483
//
// [WGS84]: https://wikipedia.org/wiki/World_Geodetic_System#WGS84
export const GEO_LOCATION_LON_KEY = ("geo.location.lon" as attribute::Key)
// GeoPostalCodeKey is the attribute Key conforming to the "geo.postal_code"
// semantic conventions. It represents the postal code associated with the
// location. Values appropriate for this field may also be known as a postcode
// or ZIP code and will vary widely from country to country.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "94040"
export const GEO_POSTAL_CODE_KEY = ("geo.postal_code" as attribute::Key)
// GeoRegionISOCodeKey is the attribute Key conforming to the
// "geo.region.iso_code" semantic conventions. It represents the region ISO code
// ([ISO 3166-2]).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CA-QC"
//
// [ISO 3166-2]: https://wikipedia.org/wiki/ISO_3166-2
export const GEO_REGION_ISO_CODE_KEY = ("geo.region.iso_code" as attribute::Key)

// GeoCountryISOCode returns an attribute KeyValue conforming to the
// "geo.country.iso_code" semantic conventions. It represents the two-letter ISO
// Country Code ([ISO 3166-1 alpha2]).
//
// [ISO 3166-1 alpha2]: https://wikipedia.org/wiki/ISO_3166-1#Codes
export function geo_country_iso_code(val: string) -> attribute::KeyValue {
    return GEO_COUNTRY_ISO_CODE_KEY.string(val)
}

// GeoLocalityName returns an attribute KeyValue conforming to the
// "geo.locality.name" semantic conventions. It represents the locality name.
// Represents the name of a city, town, village, or similar populated place.
export function geo_locality_name(val: string) -> attribute::KeyValue {
    return GEO_LOCALITY_NAME_KEY.string(val)
}

// GeoLocationLat returns an attribute KeyValue conforming to the
// "geo.location.lat" semantic conventions. It represents the latitude of the geo
// location in [WGS84].
//
// [WGS84]: https://wikipedia.org/wiki/World_Geodetic_System#WGS84
export function geo_location_lat(val: float) -> attribute::KeyValue {
    return GEO_LOCATION_LAT_KEY.float64(val)
}

// GeoLocationLon returns an attribute KeyValue conforming to the
// "geo.location.lon" semantic conventions. It represents the longitude of the
// geo location in [WGS84].
//
// [WGS84]: https://wikipedia.org/wiki/World_Geodetic_System#WGS84
export function geo_location_lon(val: float) -> attribute::KeyValue {
    return GEO_LOCATION_LON_KEY.float64(val)
}

// GeoPostalCode returns an attribute KeyValue conforming to the
// "geo.postal_code" semantic conventions. It represents the postal code
// associated with the location. Values appropriate for this field may also be
// known as a postcode or ZIP code and will vary widely from country to country.
export function geo_postal_code(val: string) -> attribute::KeyValue {
    return GEO_POSTAL_CODE_KEY.string(val)
}

// GeoRegionISOCode returns an attribute KeyValue conforming to the
// "geo.region.iso_code" semantic conventions. It represents the region ISO code
// ([ISO 3166-2]).
//
// [ISO 3166-2]: https://wikipedia.org/wiki/ISO_3166-2
export function geo_region_iso_code(val: string) -> attribute::KeyValue {
    return GEO_REGION_ISO_CODE_KEY.string(val)
}

// Enum values for geo.continent.code
// Africa
// Stability: development
export let geo_continent_code_af = GEO_CONTINENT_CODE_KEY.string("AF")
// Antarctica
// Stability: development
export let geo_continent_code_an = GEO_CONTINENT_CODE_KEY.string("AN")
// Asia
// Stability: development
export let geo_continent_code_as = GEO_CONTINENT_CODE_KEY.string("AS")
// Europe
// Stability: development
export let geo_continent_code_eu = GEO_CONTINENT_CODE_KEY.string("EU")
// North America
// Stability: development
export let geo_continent_code_na = GEO_CONTINENT_CODE_KEY.string("NA")
// Oceania
// Stability: development
export let geo_continent_code_oc = GEO_CONTINENT_CODE_KEY.string("OC")
// South America
// Stability: development
export let geo_continent_code_sa = GEO_CONTINENT_CODE_KEY.string("SA")

// Namespace: go
// GoMemoryTypeKey is the attribute Key conforming to the "go.memory.type"
// semantic conventions. It represents the type of memory.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "other", "stack"
export const GO_MEMORY_TYPE_KEY = ("go.memory.type" as attribute::Key)

// Enum values for go.memory.type
// Memory allocated from the heap that is reserved for stack space, whether or
// not it is currently in-use.
// Stability: development
export let go_memory_type_stack = GO_MEMORY_TYPE_KEY.string("stack")
// Memory used by the Go runtime, excluding other categories of memory usage
// described in this enumeration.
// Stability: development
export let go_memory_type_other = GO_MEMORY_TYPE_KEY.string("other")

// Namespace: graphql
// GraphQLDocumentKey is the attribute Key conforming to the "graphql.document"
// semantic conventions. It represents the GraphQL document being executed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: query findBookById { bookById(id: ?) { name } }
// Note: The value may be sanitized to exclude sensitive information.
export const GRAPH_QL_DOCUMENT_KEY = ("graphql.document" as attribute::Key)
// GraphQLOperationNameKey is the attribute Key conforming to the
// "graphql.operation.name" semantic conventions. It represents the name of the
// operation being executed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: findBookById
export const GRAPH_QL_OPERATION_NAME_KEY = ("graphql.operation.name" as attribute::Key)
// GraphQLOperationTypeKey is the attribute Key conforming to the
// "graphql.operation.type" semantic conventions. It represents the type of the
// operation being executed.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "query", "mutation", "subscription"
export const GRAPH_QL_OPERATION_TYPE_KEY = ("graphql.operation.type" as attribute::Key)

// GraphQLDocument returns an attribute KeyValue conforming to the
// "graphql.document" semantic conventions. It represents the GraphQL document
// being executed.
export function graph_ql_document(val: string) -> attribute::KeyValue {
    return GRAPH_QL_DOCUMENT_KEY.string(val)
}

// GraphQLOperationName returns an attribute KeyValue conforming to the
// "graphql.operation.name" semantic conventions. It represents the name of the
// operation being executed.
export function graph_ql_operation_name(val: string) -> attribute::KeyValue {
    return GRAPH_QL_OPERATION_NAME_KEY.string(val)
}

// Enum values for graphql.operation.type
// GraphQL query
// Stability: development
export let graph_ql_operation_type_query = GRAPH_QL_OPERATION_TYPE_KEY.string("query")
// GraphQL mutation
// Stability: development
export let graph_ql_operation_type_mutation = GRAPH_QL_OPERATION_TYPE_KEY.string("mutation")
// GraphQL subscription
// Stability: development
export let graph_ql_operation_type_subscription = GRAPH_QL_OPERATION_TYPE_KEY.string("subscription")

// Namespace: heroku
// HerokuAppIDKey is the attribute Key conforming to the "heroku.app.id"
// semantic conventions. It represents the unique identifier for the
// application.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2daa2797-e42b-4624-9322-ec3f968df4da"
export const HEROKU_APP_ID_KEY = ("heroku.app.id" as attribute::Key)
// HerokuReleaseCommitKey is the attribute Key conforming to the
// "heroku.release.commit" semantic conventions. It represents the commit hash
// for the current release.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "e6134959463efd8966b20e75b913cafe3f5ec"
export const HEROKU_RELEASE_COMMIT_KEY = ("heroku.release.commit" as attribute::Key)
// HerokuReleaseCreationTimestampKey is the attribute Key conforming to the
// "heroku.release.creation_timestamp" semantic conventions. It represents the
// time and date the release was created.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2022-10-23T18:00:42Z"
export const HEROKU_RELEASE_CREATION_TIMESTAMP_KEY = ("heroku.release.creation_timestamp" as attribute::Key)

// HerokuAppID returns an attribute KeyValue conforming to the "heroku.app.id"
// semantic conventions. It represents the unique identifier for the application.
export function heroku_app_id(val: string) -> attribute::KeyValue {
    return HEROKU_APP_ID_KEY.string(val)
}

// HerokuReleaseCommit returns an attribute KeyValue conforming to the
// "heroku.release.commit" semantic conventions. It represents the commit hash
// for the current release.
export function heroku_release_commit(val: string) -> attribute::KeyValue {
    return HEROKU_RELEASE_COMMIT_KEY.string(val)
}

// HerokuReleaseCreationTimestamp returns an attribute KeyValue conforming to the
// "heroku.release.creation_timestamp" semantic conventions. It represents the
// time and date the release was created.
export function heroku_release_creation_timestamp(val: string) -> attribute::KeyValue {
    return HEROKU_RELEASE_CREATION_TIMESTAMP_KEY.string(val)
}

// Namespace: host
// HostArchKey is the attribute Key conforming to the "host.arch" semantic
// conventions. It represents the CPU architecture the host system is running
// on.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HOST_ARCH_KEY = ("host.arch" as attribute::Key)
// HostCPUCacheL2SizeKey is the attribute Key conforming to the
// "host.cpu.cache.l2.size" semantic conventions. It represents the amount of
// level 2 memory cache available to the processor (in Bytes).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 12288000
export const HOST_CPU_CACHE_L2_SIZE_KEY = ("host.cpu.cache.l2.size" as attribute::Key)
// HostCPUFamilyKey is the attribute Key conforming to the "host.cpu.family"
// semantic conventions. It represents the family or generation of the CPU.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "6", "PA-RISC 1.1e"
export const HOST_CPU_FAMILY_KEY = ("host.cpu.family" as attribute::Key)
// HostCPUModelIDKey is the attribute Key conforming to the "host.cpu.model.id"
// semantic conventions. It represents the model identifier. It provides more
// granular information about the CPU, distinguishing it from other CPUs within
// the same family.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "6", "9000/778/B180L"
export const HOST_CPU_MODEL_ID_KEY = ("host.cpu.model.id" as attribute::Key)
// HostCPUModelNameKey is the attribute Key conforming to the
// "host.cpu.model.name" semantic conventions. It represents the model
// designation of the processor.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "11th Gen Intel(R) Core(TM) i7-1185G7 @ 3.00GHz"
export const HOST_CPU_MODEL_NAME_KEY = ("host.cpu.model.name" as attribute::Key)
// HostCPUSteppingKey is the attribute Key conforming to the "host.cpu.stepping"
// semantic conventions. It represents the stepping or core revisions.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1", "r1p1"
export const HOST_CPU_STEPPING_KEY = ("host.cpu.stepping" as attribute::Key)
// HostCPUVendorIDKey is the attribute Key conforming to the
// "host.cpu.vendor.id" semantic conventions. It represents the processor
// manufacturer identifier. A maximum 12-character string.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "GenuineIntel"
// Note: [CPUID] command returns the vendor ID string in EBX, EDX and ECX
// registers. Writing these to memory in this order results in a 12-character
// string.
//
// [CPUID]: https://wiki.osdev.org/CPUID
export const HOST_CPU_VENDOR_ID_KEY = ("host.cpu.vendor.id" as attribute::Key)
// HostIDKey is the attribute Key conforming to the "host.id" semantic
// conventions. It represents the unique host ID. For Cloud, this must be the
// instance_id assigned by the cloud provider. For non-containerized systems,
// this should be the `machine-id`. See the table below for the sources to use
// to determine the `machine-id` based on operating system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "fdbf79e8af94cb7f9e8df36789187052"
export const HOST_ID_KEY = ("host.id" as attribute::Key)
// HostImageIDKey is the attribute Key conforming to the "host.image.id"
// semantic conventions. It represents the VM image ID or host OS image ID. For
// Cloud, this value is from the provider.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "ami-07b06b442921831e5"
export const HOST_IMAGE_ID_KEY = ("host.image.id" as attribute::Key)
// HostImageNameKey is the attribute Key conforming to the "host.image.name"
// semantic conventions. It represents the name of the VM image or OS install
// the host was instantiated from.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "infra-ami-eks-worker-node-7d4ec78312", "CentOS-8-x86_64-1905"
export const HOST_IMAGE_NAME_KEY = ("host.image.name" as attribute::Key)
// HostImageVersionKey is the attribute Key conforming to the
// "host.image.version" semantic conventions. It represents the version string
// of the VM image or host OS as defined in [Version Attributes].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0.1"
//
// [Version Attributes]: /docs/resource/README.md#version-attributes
export const HOST_IMAGE_VERSION_KEY = ("host.image.version" as attribute::Key)
// HostIPKey is the attribute Key conforming to the "host.ip" semantic
// conventions. It represents the available IP addresses of the host, excluding
// loopback interfaces.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "192.168.1.140", "fe80::abc2:4a28:737a:609e"
// Note: IPv4 Addresses MUST be specified in dotted-quad notation. IPv6
// addresses MUST be specified in the [RFC 5952] format.
//
// [RFC 5952]: https://www.rfc-editor.org/rfc/rfc5952.html
export const HOST_IP_KEY = ("host.ip" as attribute::Key)
// HostMacKey is the attribute Key conforming to the "host.mac" semantic
// conventions. It represents the available MAC addresses of the host, excluding
// loopback interfaces.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "AC-DE-48-23-45-67", "AC-DE-48-23-45-67-01-9F"
// Note: MAC Addresses MUST be represented in [IEEE RA hexadecimal form]: as
// hyphen-separated octets in uppercase hexadecimal form from most to least
// significant.
//
// [IEEE RA hexadecimal form]: https://standards.ieee.org/wp-content/uploads/import/documents/tutorials/eui.pdf
export const HOST_MAC_KEY = ("host.mac" as attribute::Key)
// HostNameKey is the attribute Key conforming to the "host.name" semantic
// conventions. It represents the name of the host. On Unix systems, it may
// contain what the hostname command returns, or the fully qualified hostname,
// or another name specified by the user.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry-test"
export const HOST_NAME_KEY = ("host.name" as attribute::Key)
// HostTypeKey is the attribute Key conforming to the "host.type" semantic
// conventions. It represents the type of host. For Cloud, this must be the
// machine type.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "n1-standard-1"
export const HOST_TYPE_KEY = ("host.type" as attribute::Key)

// HostCPUCacheL2Size returns an attribute KeyValue conforming to the
// "host.cpu.cache.l2.size" semantic conventions. It represents the amount of
// level 2 memory cache available to the processor (in Bytes).
export function host_cpu_cache_l2_size(val: integer) -> attribute::KeyValue {
    return HOST_CPU_CACHE_L2_SIZE_KEY.int(val)
}

// HostCPUFamily returns an attribute KeyValue conforming to the
// "host.cpu.family" semantic conventions. It represents the family or generation
// of the CPU.
export function host_cpu_family(val: string) -> attribute::KeyValue {
    return HOST_CPU_FAMILY_KEY.string(val)
}

// HostCPUModelID returns an attribute KeyValue conforming to the
// "host.cpu.model.id" semantic conventions. It represents the model identifier.
// It provides more granular information about the CPU, distinguishing it from
// other CPUs within the same family.
export function host_cpu_model_id(val: string) -> attribute::KeyValue {
    return HOST_CPU_MODEL_ID_KEY.string(val)
}

// HostCPUModelName returns an attribute KeyValue conforming to the
// "host.cpu.model.name" semantic conventions. It represents the model
// designation of the processor.
export function host_cpu_model_name(val: string) -> attribute::KeyValue {
    return HOST_CPU_MODEL_NAME_KEY.string(val)
}

// HostCPUStepping returns an attribute KeyValue conforming to the
// "host.cpu.stepping" semantic conventions. It represents the stepping or core
// revisions.
export function host_cpu_stepping(val: string) -> attribute::KeyValue {
    return HOST_CPU_STEPPING_KEY.string(val)
}

// HostCPUVendorID returns an attribute KeyValue conforming to the
// "host.cpu.vendor.id" semantic conventions. It represents the processor
// manufacturer identifier. A maximum 12-character string.
export function host_cpu_vendor_id(val: string) -> attribute::KeyValue {
    return HOST_CPU_VENDOR_ID_KEY.string(val)
}

// HostID returns an attribute KeyValue conforming to the "host.id" semantic
// conventions. It represents the unique host ID. For Cloud, this must be the
// instance_id assigned by the cloud provider. For non-containerized systems,
// this should be the `machine-id`. See the table below for the sources to use to
// determine the `machine-id` based on operating system.
export function host_id(val: string) -> attribute::KeyValue {
    return HOST_ID_KEY.string(val)
}

// HostImageID returns an attribute KeyValue conforming to the "host.image.id"
// semantic conventions. It represents the VM image ID or host OS image ID. For
// Cloud, this value is from the provider.
export function host_image_id(val: string) -> attribute::KeyValue {
    return HOST_IMAGE_ID_KEY.string(val)
}

// HostImageName returns an attribute KeyValue conforming to the
// "host.image.name" semantic conventions. It represents the name of the VM image
// or OS install the host was instantiated from.
export function host_image_name(val: string) -> attribute::KeyValue {
    return HOST_IMAGE_NAME_KEY.string(val)
}

// HostImageVersion returns an attribute KeyValue conforming to the
// "host.image.version" semantic conventions. It represents the version string of
// the VM image or host OS as defined in [Version Attributes].
//
// [Version Attributes]: /docs/resource/README.md#version-attributes
export function host_image_version(val: string) -> attribute::KeyValue {
    return HOST_IMAGE_VERSION_KEY.string(val)
}

// HostIP returns an attribute KeyValue conforming to the "host.ip" semantic
// conventions. It represents the available IP addresses of the host, excluding
// loopback interfaces.
export function host_ip(val: [string]...) -> attribute::KeyValue {
    return HOST_IP_KEY.string_slice(val)
}

// HostMac returns an attribute KeyValue conforming to the "host.mac" semantic
// conventions. It represents the available MAC addresses of the host, excluding
// loopback interfaces.
export function host_mac(val: [string]...) -> attribute::KeyValue {
    return HOST_MAC_KEY.string_slice(val)
}

// HostName returns an attribute KeyValue conforming to the "host.name" semantic
// conventions. It represents the name of the host. On Unix systems, it may
// contain what the hostname command returns, or the fully qualified hostname, or
// another name specified by the user.
export function host_name(val: string) -> attribute::KeyValue {
    return HOST_NAME_KEY.string(val)
}

// HostType returns an attribute KeyValue conforming to the "host.type" semantic
// conventions. It represents the type of host. For Cloud, this must be the
// machine type.
export function host_type(val: string) -> attribute::KeyValue {
    return HOST_TYPE_KEY.string(val)
}

// Enum values for host.arch
// AMD64
// Stability: development
export let host_arch_amd64 = HOST_ARCH_KEY.string("amd64")
// ARM32
// Stability: development
export let host_arch_arm32 = HOST_ARCH_KEY.string("arm32")
// ARM64
// Stability: development
export let host_arch_arm64 = HOST_ARCH_KEY.string("arm64")
// Itanium
// Stability: development
export let host_arch_ia64 = HOST_ARCH_KEY.string("ia64")
// 32-bit PowerPC
// Stability: development
export let host_arch_ppc32 = HOST_ARCH_KEY.string("ppc32")
// 64-bit PowerPC
// Stability: development
export let host_arch_ppc64 = HOST_ARCH_KEY.string("ppc64")
// IBM z/Architecture
// Stability: development
export let host_arch_s390x = HOST_ARCH_KEY.string("s390x")
// 32-bit x86
// Stability: development
export let host_arch_x86 = HOST_ARCH_KEY.string("x86")

// Namespace: http
// HTTPConnectionStateKey is the attribute Key conforming to the
// "http.connection.state" semantic conventions. It represents the state of the
// HTTP connection in the HTTP connection pool.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "active", "idle"
export const HTTP_CONNECTION_STATE_KEY = ("http.connection.state" as attribute::Key)
// HTTPRequestBodySizeKey is the attribute Key conforming to the
// "http.request.body.size" semantic conventions. It represents the size of the
// request payload body in bytes. This is the number of bytes transferred
// excluding headers and is often, but not always, present as the
// [Content-Length] header. For requests using transport encoding, this should
// be the compressed size.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// [Content-Length]: https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length
export const HTTP_REQUEST_BODY_SIZE_KEY = ("http.request.body.size" as attribute::Key)
// HTTPRequestMethodKey is the attribute Key conforming to the
// "http.request.method" semantic conventions. It represents the HTTP request
// method.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "GET", "POST", "HEAD"
// Note: HTTP request method value SHOULD be "known" to the instrumentation.
// By default, this convention defines "known" methods as the ones listed in
// [RFC9110]
// and the PATCH method defined in [RFC5789].
//
// If the HTTP request method is not known to instrumentation, it MUST set the
// `http.request.method` attribute to `_OTHER`.
//
// If the HTTP instrumentation could end up converting valid HTTP request
// methods to `_OTHER`, then it MUST provide a way to override
// the list of known HTTP methods. If this override is done via environment
// variable, then the environment variable MUST be named
// OTEL_INSTRUMENTATION_HTTP_KNOWN_METHODS and support a comma-separated list of
// case-sensitive known HTTP methods
// (this list MUST be a full override of the default known method, it is not a
// list of known methods in addition to the defaults).
//
// HTTP method names are case-sensitive and `http.request.method` attribute
// value MUST match a known HTTP method name exactly.
// Instrumentations for specific web frameworks that consider HTTP methods to be
// case insensitive, SHOULD populate a canonical equivalent.
// Tracing instrumentations that do so, MUST also set
// `http.request.method_original` to the original value.
//
// [RFC9110]: https://www.rfc-editor.org/rfc/rfc9110.html#name-methods
// [RFC5789]: https://www.rfc-editor.org/rfc/rfc5789.html
export const HTTP_REQUEST_METHOD_KEY = ("http.request.method" as attribute::Key)
// HTTPRequestMethodOriginalKey is the attribute Key conforming to the
// "http.request.method_original" semantic conventions. It represents the
// original HTTP method sent by the client in the request line.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "GeT", "ACL", "foo"
export const HTTP_REQUEST_METHOD_ORIGINAL_KEY = ("http.request.method_original" as attribute::Key)
// HTTPRequestResendCountKey is the attribute Key conforming to the
// "http.request.resend_count" semantic conventions. It represents the ordinal
// number of request resending attempt (for any reason, including redirects).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Note: The resend count SHOULD be updated each time an HTTP request gets
// resent by the client, regardless of what was the cause of the resending (e.g.
// redirection, authorization failure, 503 Server Unavailable, network issues,
// or any other).
export const HTTP_REQUEST_RESEND_COUNT_KEY = ("http.request.resend_count" as attribute::Key)
// HTTPRequestSizeKey is the attribute Key conforming to the "http.request.size"
// semantic conventions. It represents the total size of the request in bytes.
// This should be the total number of bytes sent over the wire, including the
// request line (HTTP/1.1), framing (HTTP/2 and HTTP/3), headers, and request
// body if any.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const HTTP_REQUEST_SIZE_KEY = ("http.request.size" as attribute::Key)
// HTTPResponseBodySizeKey is the attribute Key conforming to the
// "http.response.body.size" semantic conventions. It represents the size of the
// response payload body in bytes. This is the number of bytes transferred
// excluding headers and is often, but not always, present as the
// [Content-Length] header. For requests using transport encoding, this should
// be the compressed size.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// [Content-Length]: https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length
export const HTTP_RESPONSE_BODY_SIZE_KEY = ("http.response.body.size" as attribute::Key)
// HTTPResponseSizeKey is the attribute Key conforming to the
// "http.response.size" semantic conventions. It represents the total size of
// the response in bytes. This should be the total number of bytes sent over the
// wire, including the status line (HTTP/1.1), framing (HTTP/2 and HTTP/3),
// headers, and response body and trailers if any.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const HTTP_RESPONSE_SIZE_KEY = ("http.response.size" as attribute::Key)
// HTTPResponseStatusCodeKey is the attribute Key conforming to the
// "http.response.status_code" semantic conventions. It represents the
// [HTTP response status code].
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: 200
//
// [HTTP response status code]: https://tools.ietf.org/html/rfc7231#section-6
export const HTTP_RESPONSE_STATUS_CODE_KEY = ("http.response.status_code" as attribute::Key)
// HTTPRouteKey is the attribute Key conforming to the "http.route" semantic
// conventions. It represents the matched route, that is, the path template in
// the format used by the respective server framework.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "/users/:userID?", "{controller}/{action}/{id?}"
// Note: MUST NOT be populated when this is not supported by the HTTP server
// framework as the route attribute should have low-cardinality and the URI path
// can NOT substitute it.
// SHOULD include the [application root] if there is one.
//
// [application root]: /docs/http/http-spans.md#http-server-definitions
export const HTTP_ROUTE_KEY = ("http.route" as attribute::Key)

// HTTPRequestBodySize returns an attribute KeyValue conforming to the
// "http.request.body.size" semantic conventions. It represents the size of the
// request payload body in bytes. This is the number of bytes transferred
// excluding headers and is often, but not always, present as the
// [Content-Length] header. For requests using transport encoding, this should be
// the compressed size.
//
// [Content-Length]: https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length
export function http_request_body_size(val: integer) -> attribute::KeyValue {
    return HTTP_REQUEST_BODY_SIZE_KEY.int(val)
}

// HTTPRequestHeader returns an attribute KeyValue conforming to the
// "http.request.header" semantic conventions. It represents the HTTP request
// headers, `<key>` being the normalized HTTP Header name (lowercase), the value
// being the header values.
export function http_request_header(key: string, val: [string]...) -> attribute::KeyValue {
    return attribute::string_slice("http.request.header." + key, val)
}

// HTTPRequestMethodOriginal returns an attribute KeyValue conforming to the
// "http.request.method_original" semantic conventions. It represents the
// original HTTP method sent by the client in the request line.
export function http_request_method_original(val: string) -> attribute::KeyValue {
    return HTTP_REQUEST_METHOD_ORIGINAL_KEY.string(val)
}

// HTTPRequestResendCount returns an attribute KeyValue conforming to the
// "http.request.resend_count" semantic conventions. It represents the ordinal
// number of request resending attempt (for any reason, including redirects).
export function http_request_resend_count(val: integer) -> attribute::KeyValue {
    return HTTP_REQUEST_RESEND_COUNT_KEY.int(val)
}

// HTTPRequestSize returns an attribute KeyValue conforming to the
// "http.request.size" semantic conventions. It represents the total size of the
// request in bytes. This should be the total number of bytes sent over the wire,
// including the request line (HTTP/1.1), framing (HTTP/2 and HTTP/3), headers,
// and request body if any.
export function http_request_size(val: integer) -> attribute::KeyValue {
    return HTTP_REQUEST_SIZE_KEY.int(val)
}

// HTTPResponseBodySize returns an attribute KeyValue conforming to the
// "http.response.body.size" semantic conventions. It represents the size of the
// response payload body in bytes. This is the number of bytes transferred
// excluding headers and is often, but not always, present as the
// [Content-Length] header. For requests using transport encoding, this should be
// the compressed size.
//
// [Content-Length]: https://www.rfc-editor.org/rfc/rfc9110.html#field.content-length
export function http_response_body_size(val: integer) -> attribute::KeyValue {
    return HTTP_RESPONSE_BODY_SIZE_KEY.int(val)
}

// HTTPResponseHeader returns an attribute KeyValue conforming to the
// "http.response.header" semantic conventions. It represents the HTTP response
// headers, `<key>` being the normalized HTTP Header name (lowercase), the value
// being the header values.
export function http_response_header(key: string, val: [string]...) -> attribute::KeyValue {
    return attribute::string_slice("http.response.header." + key, val)
}

// HTTPResponseSize returns an attribute KeyValue conforming to the
// "http.response.size" semantic conventions. It represents the total size of the
// response in bytes. This should be the total number of bytes sent over the
// wire, including the status line (HTTP/1.1), framing (HTTP/2 and HTTP/3),
// headers, and response body and trailers if any.
export function http_response_size(val: integer) -> attribute::KeyValue {
    return HTTP_RESPONSE_SIZE_KEY.int(val)
}

// HTTPResponseStatusCode returns an attribute KeyValue conforming to the
// "http.response.status_code" semantic conventions. It represents the
// [HTTP response status code].
//
// [HTTP response status code]: https://tools.ietf.org/html/rfc7231#section-6
export function http_response_status_code(val: integer) -> attribute::KeyValue {
    return HTTP_RESPONSE_STATUS_CODE_KEY.int(val)
}

// HTTPRoute returns an attribute KeyValue conforming to the "http.route"
// semantic conventions. It represents the matched route, that is, the path
// template in the format used by the respective server framework.
export function http_route(val: string) -> attribute::KeyValue {
    return HTTP_ROUTE_KEY.string(val)
}

// Enum values for http.connection.state
// active state.
// Stability: development
export let http_connection_state_active = HTTP_CONNECTION_STATE_KEY.string("active")
// idle state.
// Stability: development
export let http_connection_state_idle = HTTP_CONNECTION_STATE_KEY.string("idle")

// Enum values for http.request.method
// CONNECT method.
// Stability: stable
export let http_request_method_connect = HTTP_REQUEST_METHOD_KEY.string("CONNECT")
// DELETE method.
// Stability: stable
export let http_request_method_delete = HTTP_REQUEST_METHOD_KEY.string("DELETE")
// GET method.
// Stability: stable
export let http_request_method_get = HTTP_REQUEST_METHOD_KEY.string("GET")
// HEAD method.
// Stability: stable
export let http_request_method_head = HTTP_REQUEST_METHOD_KEY.string("HEAD")
// OPTIONS method.
// Stability: stable
export let http_request_method_options = HTTP_REQUEST_METHOD_KEY.string("OPTIONS")
// PATCH method.
// Stability: stable
export let http_request_method_patch = HTTP_REQUEST_METHOD_KEY.string("PATCH")
// POST method.
// Stability: stable
export let http_request_method_post = HTTP_REQUEST_METHOD_KEY.string("POST")
// PUT method.
// Stability: stable
export let http_request_method_put = HTTP_REQUEST_METHOD_KEY.string("PUT")
// TRACE method.
// Stability: stable
export let http_request_method_trace = HTTP_REQUEST_METHOD_KEY.string("TRACE")
// Any HTTP method that the instrumentation has no prior knowledge of.
// Stability: stable
export let http_request_method_other = HTTP_REQUEST_METHOD_KEY.string("_OTHER")

// Namespace: hw
// HwBatteryCapacityKey is the attribute Key conforming to the
// "hw.battery.capacity" semantic conventions. It represents the design capacity
// in Watts-hours or Amper-hours.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "9.3Ah", "50Wh"
export const HW_BATTERY_CAPACITY_KEY = ("hw.battery.capacity" as attribute::Key)
// HwBatteryChemistryKey is the attribute Key conforming to the
// "hw.battery.chemistry" semantic conventions. It represents the battery
// [chemistry], e.g. Lithium-Ion, Nickel-Cadmium, etc.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Li-ion", "NiMH"
//
// [chemistry]: https://schemas.dmtf.org/wbem/cim-html/2.31.0/CIM_Battery.html
export const HW_BATTERY_CHEMISTRY_KEY = ("hw.battery.chemistry" as attribute::Key)
// HwBatteryStateKey is the attribute Key conforming to the "hw.battery.state"
// semantic conventions. It represents the current state of the battery.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_BATTERY_STATE_KEY = ("hw.battery.state" as attribute::Key)
// HwBiosVersionKey is the attribute Key conforming to the "hw.bios_version"
// semantic conventions. It represents the BIOS version of the hardware
// component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1.2.3"
export const HW_BIOS_VERSION_KEY = ("hw.bios_version" as attribute::Key)
// HwDriverVersionKey is the attribute Key conforming to the "hw.driver_version"
// semantic conventions. It represents the driver version for the hardware
// component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "10.2.1-3"
export const HW_DRIVER_VERSION_KEY = ("hw.driver_version" as attribute::Key)
// HwEnclosureTypeKey is the attribute Key conforming to the "hw.enclosure.type"
// semantic conventions. It represents the type of the enclosure (useful for
// modular systems).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Computer", "Storage", "Switch"
export const HW_ENCLOSURE_TYPE_KEY = ("hw.enclosure.type" as attribute::Key)
// HwFirmwareVersionKey is the attribute Key conforming to the
// "hw.firmware_version" semantic conventions. It represents the firmware
// version of the hardware component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2.0.1"
export const HW_FIRMWARE_VERSION_KEY = ("hw.firmware_version" as attribute::Key)
// HwGpuTaskKey is the attribute Key conforming to the "hw.gpu.task" semantic
// conventions. It represents the type of task the GPU is performing.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_GPU_TASK_KEY = ("hw.gpu.task" as attribute::Key)
// HwIDKey is the attribute Key conforming to the "hw.id" semantic conventions.
// It represents an identifier for the hardware component, unique within the
// monitored host.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "win32battery_battery_testsysa33_1"
export const HW_ID_KEY = ("hw.id" as attribute::Key)
// HwLimitTypeKey is the attribute Key conforming to the "hw.limit_type"
// semantic conventions. It represents the type of limit for hardware
// components.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_LIMIT_TYPE_KEY = ("hw.limit_type" as attribute::Key)
// HwLogicalDiskRaidLevelKey is the attribute Key conforming to the
// "hw.logical_disk.raid_level" semantic conventions. It represents the RAID
// Level of the logical disk.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "RAID0+1", "RAID5", "RAID10"
export const HW_LOGICAL_DISK_RAID_LEVEL_KEY = ("hw.logical_disk.raid_level" as attribute::Key)
// HwLogicalDiskStateKey is the attribute Key conforming to the
// "hw.logical_disk.state" semantic conventions. It represents the state of the
// logical disk space usage.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_LOGICAL_DISK_STATE_KEY = ("hw.logical_disk.state" as attribute::Key)
// HwMemoryTypeKey is the attribute Key conforming to the "hw.memory.type"
// semantic conventions. It represents the type of the memory module.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "DDR4", "DDR5", "LPDDR5"
export const HW_MEMORY_TYPE_KEY = ("hw.memory.type" as attribute::Key)
// HwModelKey is the attribute Key conforming to the "hw.model" semantic
// conventions. It represents the descriptive model name of the hardware
// component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "PERC H740P", "Intel(R) Core(TM) i7-10700K", "Dell XPS 15 Battery"
export const HW_MODEL_KEY = ("hw.model" as attribute::Key)
// HwNameKey is the attribute Key conforming to the "hw.name" semantic
// conventions. It represents an easily-recognizable name for the hardware
// component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "eth0"
export const HW_NAME_KEY = ("hw.name" as attribute::Key)
// HwNetworkLogicalAddressesKey is the attribute Key conforming to the
// "hw.network.logical_addresses" semantic conventions. It represents the
// logical addresses of the adapter (e.g. IP address, or WWPN).
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "172.16.8.21", "57.11.193.42"
export const HW_NETWORK_LOGICAL_ADDRESSES_KEY = ("hw.network.logical_addresses" as attribute::Key)
// HwNetworkPhysicalAddressKey is the attribute Key conforming to the
// "hw.network.physical_address" semantic conventions. It represents the
// physical address of the adapter (e.g. MAC address, or WWNN).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "00-90-F5-E9-7B-36"
export const HW_NETWORK_PHYSICAL_ADDRESS_KEY = ("hw.network.physical_address" as attribute::Key)
// HwParentKey is the attribute Key conforming to the "hw.parent" semantic
// conventions. It represents the unique identifier of the parent component
// (typically the `hw.id` attribute of the enclosure, or disk controller).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "dellStorage_perc_0"
export const HW_PARENT_KEY = ("hw.parent" as attribute::Key)
// HwPhysicalDiskSmartAttributeKey is the attribute Key conforming to the
// "hw.physical_disk.smart_attribute" semantic conventions. It represents the
// [S.M.A.R.T.] (Self-Monitoring, Analysis, and Reporting Technology) attribute
// of the physical disk.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Spin Retry Count", "Seek Error Rate", "Raw Read Error Rate"
//
// [S.M.A.R.T.]: https://wikipedia.org/wiki/S.M.A.R.T.
export const HW_PHYSICAL_DISK_SMART_ATTRIBUTE_KEY = ("hw.physical_disk.smart_attribute" as attribute::Key)
// HwPhysicalDiskStateKey is the attribute Key conforming to the
// "hw.physical_disk.state" semantic conventions. It represents the state of the
// physical disk endurance utilization.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_PHYSICAL_DISK_STATE_KEY = ("hw.physical_disk.state" as attribute::Key)
// HwPhysicalDiskTypeKey is the attribute Key conforming to the
// "hw.physical_disk.type" semantic conventions. It represents the type of the
// physical disk.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "HDD", "SSD", "10K"
export const HW_PHYSICAL_DISK_TYPE_KEY = ("hw.physical_disk.type" as attribute::Key)
// HwSensorLocationKey is the attribute Key conforming to the
// "hw.sensor_location" semantic conventions. It represents the location of the
// sensor.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "cpu0", "ps1", "INLET", "CPU0_DIE", "AMBIENT", "MOTHERBOARD", "PS0
// V3_3", "MAIN_12V", "CPU_VCORE"
export const HW_SENSOR_LOCATION_KEY = ("hw.sensor_location" as attribute::Key)
// HwSerialNumberKey is the attribute Key conforming to the "hw.serial_number"
// semantic conventions. It represents the serial number of the hardware
// component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CNFCP0123456789"
export const HW_SERIAL_NUMBER_KEY = ("hw.serial_number" as attribute::Key)
// HwStateKey is the attribute Key conforming to the "hw.state" semantic
// conventions. It represents the current state of the component.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_STATE_KEY = ("hw.state" as attribute::Key)
// HwTapeDriveOperationTypeKey is the attribute Key conforming to the
// "hw.tape_drive.operation_type" semantic conventions. It represents the type
// of tape drive operation.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const HW_TAPE_DRIVE_OPERATION_TYPE_KEY = ("hw.tape_drive.operation_type" as attribute::Key)
// HwTypeKey is the attribute Key conforming to the "hw.type" semantic
// conventions. It represents the type of the component.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: Describes the category of the hardware component for which `hw.state`
// is being reported. For example, `hw.type=temperature` along with
// `hw.state=degraded` would indicate that the temperature of the hardware
// component has been reported as `degraded`.
export const HW_TYPE_KEY = ("hw.type" as attribute::Key)
// HwVendorKey is the attribute Key conforming to the "hw.vendor" semantic
// conventions. It represents the vendor name of the hardware component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Dell", "HP", "Intel", "AMD", "LSI", "Lenovo"
export const HW_VENDOR_KEY = ("hw.vendor" as attribute::Key)

// HwBatteryCapacity returns an attribute KeyValue conforming to the
// "hw.battery.capacity" semantic conventions. It represents the design capacity
// in Watts-hours or Amper-hours.
export function hw_battery_capacity(val: string) -> attribute::KeyValue {
    return HW_BATTERY_CAPACITY_KEY.string(val)
}

// HwBatteryChemistry returns an attribute KeyValue conforming to the
// "hw.battery.chemistry" semantic conventions. It represents the battery
// [chemistry], e.g. Lithium-Ion, Nickel-Cadmium, etc.
//
// [chemistry]: https://schemas.dmtf.org/wbem/cim-html/2.31.0/CIM_Battery.html
export function hw_battery_chemistry(val: string) -> attribute::KeyValue {
    return HW_BATTERY_CHEMISTRY_KEY.string(val)
}

// HwBiosVersion returns an attribute KeyValue conforming to the
// "hw.bios_version" semantic conventions. It represents the BIOS version of the
// hardware component.
export function hw_bios_version(val: string) -> attribute::KeyValue {
    return HW_BIOS_VERSION_KEY.string(val)
}

// HwDriverVersion returns an attribute KeyValue conforming to the
// "hw.driver_version" semantic conventions. It represents the driver version for
// the hardware component.
export function hw_driver_version(val: string) -> attribute::KeyValue {
    return HW_DRIVER_VERSION_KEY.string(val)
}

// HwEnclosureType returns an attribute KeyValue conforming to the
// "hw.enclosure.type" semantic conventions. It represents the type of the
// enclosure (useful for modular systems).
export function hw_enclosure_type(val: string) -> attribute::KeyValue {
    return HW_ENCLOSURE_TYPE_KEY.string(val)
}

// HwFirmwareVersion returns an attribute KeyValue conforming to the
// "hw.firmware_version" semantic conventions. It represents the firmware version
// of the hardware component.
export function hw_firmware_version(val: string) -> attribute::KeyValue {
    return HW_FIRMWARE_VERSION_KEY.string(val)
}

// HwID returns an attribute KeyValue conforming to the "hw.id" semantic
// conventions. It represents an identifier for the hardware component, unique
// within the monitored host.
export function hw_id(val: string) -> attribute::KeyValue {
    return HW_ID_KEY.string(val)
}

// HwLogicalDiskRaidLevel returns an attribute KeyValue conforming to the
// "hw.logical_disk.raid_level" semantic conventions. It represents the RAID
// Level of the logical disk.
export function hw_logical_disk_raid_level(val: string) -> attribute::KeyValue {
    return HW_LOGICAL_DISK_RAID_LEVEL_KEY.string(val)
}

// HwMemoryType returns an attribute KeyValue conforming to the "hw.memory.type"
// semantic conventions. It represents the type of the memory module.
export function hw_memory_type(val: string) -> attribute::KeyValue {
    return HW_MEMORY_TYPE_KEY.string(val)
}

// HwModel returns an attribute KeyValue conforming to the "hw.model" semantic
// conventions. It represents the descriptive model name of the hardware
// component.
export function hw_model(val: string) -> attribute::KeyValue {
    return HW_MODEL_KEY.string(val)
}

// HwName returns an attribute KeyValue conforming to the "hw.name" semantic
// conventions. It represents an easily-recognizable name for the hardware
// component.
export function hw_name(val: string) -> attribute::KeyValue {
    return HW_NAME_KEY.string(val)
}

// HwNetworkLogicalAddresses returns an attribute KeyValue conforming to the
// "hw.network.logical_addresses" semantic conventions. It represents the logical
// addresses of the adapter (e.g. IP address, or WWPN).
export function hw_network_logical_addresses(val: [string]...) -> attribute::KeyValue {
    return HW_NETWORK_LOGICAL_ADDRESSES_KEY.string_slice(val)
}

// HwNetworkPhysicalAddress returns an attribute KeyValue conforming to the
// "hw.network.physical_address" semantic conventions. It represents the physical
// address of the adapter (e.g. MAC address, or WWNN).
export function hw_network_physical_address(val: string) -> attribute::KeyValue {
    return HW_NETWORK_PHYSICAL_ADDRESS_KEY.string(val)
}

// HwParent returns an attribute KeyValue conforming to the "hw.parent" semantic
// conventions. It represents the unique identifier of the parent component
// (typically the `hw.id` attribute of the enclosure, or disk controller).
export function hw_parent(val: string) -> attribute::KeyValue {
    return HW_PARENT_KEY.string(val)
}

// HwPhysicalDiskSmartAttribute returns an attribute KeyValue conforming to the
// "hw.physical_disk.smart_attribute" semantic conventions. It represents the
// [S.M.A.R.T.] (Self-Monitoring, Analysis, and Reporting Technology) attribute
// of the physical disk.
//
// [S.M.A.R.T.]: https://wikipedia.org/wiki/S.M.A.R.T.
export function hw_physical_disk_smart_attribute(val: string) -> attribute::KeyValue {
    return HW_PHYSICAL_DISK_SMART_ATTRIBUTE_KEY.string(val)
}

// HwPhysicalDiskType returns an attribute KeyValue conforming to the
// "hw.physical_disk.type" semantic conventions. It represents the type of the
// physical disk.
export function hw_physical_disk_type(val: string) -> attribute::KeyValue {
    return HW_PHYSICAL_DISK_TYPE_KEY.string(val)
}

// HwSensorLocation returns an attribute KeyValue conforming to the
// "hw.sensor_location" semantic conventions. It represents the location of the
// sensor.
export function hw_sensor_location(val: string) -> attribute::KeyValue {
    return HW_SENSOR_LOCATION_KEY.string(val)
}

// HwSerialNumber returns an attribute KeyValue conforming to the
// "hw.serial_number" semantic conventions. It represents the serial number of
// the hardware component.
export function hw_serial_number(val: string) -> attribute::KeyValue {
    return HW_SERIAL_NUMBER_KEY.string(val)
}

// HwVendor returns an attribute KeyValue conforming to the "hw.vendor" semantic
// conventions. It represents the vendor name of the hardware component.
export function hw_vendor(val: string) -> attribute::KeyValue {
    return HW_VENDOR_KEY.string(val)
}

// Enum values for hw.battery.state
// Charging
// Stability: development
export let hw_battery_state_charging = HW_BATTERY_STATE_KEY.string("charging")
// Discharging
// Stability: development
export let hw_battery_state_discharging = HW_BATTERY_STATE_KEY.string("discharging")

// Enum values for hw.gpu.task
// Decoder
// Stability: development
export let hw_gpu_task_decoder = HW_GPU_TASK_KEY.string("decoder")
// Encoder
// Stability: development
export let hw_gpu_task_encoder = HW_GPU_TASK_KEY.string("encoder")
// General
// Stability: development
export let hw_gpu_task_general = HW_GPU_TASK_KEY.string("general")

// Enum values for hw.limit_type
// Critical
// Stability: development
export let hw_limit_type_critical = HW_LIMIT_TYPE_KEY.string("critical")
// Degraded
// Stability: development
export let hw_limit_type_degraded = HW_LIMIT_TYPE_KEY.string("degraded")
// High Critical
// Stability: development
export let hw_limit_type_high_critical = HW_LIMIT_TYPE_KEY.string("high.critical")
// High Degraded
// Stability: development
export let hw_limit_type_high_degraded = HW_LIMIT_TYPE_KEY.string("high.degraded")
// Low Critical
// Stability: development
export let hw_limit_type_low_critical = HW_LIMIT_TYPE_KEY.string("low.critical")
// Low Degraded
// Stability: development
export let hw_limit_type_low_degraded = HW_LIMIT_TYPE_KEY.string("low.degraded")
// Maximum
// Stability: development
export let hw_limit_type_max = HW_LIMIT_TYPE_KEY.string("max")
// Throttled
// Stability: development
export let hw_limit_type_throttled = HW_LIMIT_TYPE_KEY.string("throttled")
// Turbo
// Stability: development
export let hw_limit_type_turbo = HW_LIMIT_TYPE_KEY.string("turbo")

// Enum values for hw.logical_disk.state
// Used
// Stability: development
export let hw_logical_disk_state_used = HW_LOGICAL_DISK_STATE_KEY.string("used")
// Free
// Stability: development
export let hw_logical_disk_state_free = HW_LOGICAL_DISK_STATE_KEY.string("free")

// Enum values for hw.physical_disk.state
// Remaining
// Stability: development
export let hw_physical_disk_state_remaining = HW_PHYSICAL_DISK_STATE_KEY.string("remaining")

// Enum values for hw.state
// Degraded
// Stability: development
export let hw_state_degraded = HW_STATE_KEY.string("degraded")
// Failed
// Stability: development
export let hw_state_failed = HW_STATE_KEY.string("failed")
// Needs Cleaning
// Stability: development
export let hw_state_needs_cleaning = HW_STATE_KEY.string("needs_cleaning")
// OK
// Stability: development
export let hw_state_ok = HW_STATE_KEY.string("ok")
// Predicted Failure
// Stability: development
export let hw_state_predicted_failure = HW_STATE_KEY.string("predicted_failure")

// Enum values for hw.tape_drive.operation_type
// Mount
// Stability: development
export let hw_tape_drive_operation_type_mount = HW_TAPE_DRIVE_OPERATION_TYPE_KEY.string("mount")
// Unmount
// Stability: development
export let hw_tape_drive_operation_type_unmount = HW_TAPE_DRIVE_OPERATION_TYPE_KEY.string("unmount")
// Clean
// Stability: development
export let hw_tape_drive_operation_type_clean = HW_TAPE_DRIVE_OPERATION_TYPE_KEY.string("clean")

// Enum values for hw.type
// Battery
// Stability: development
export let hw_type_battery = HW_TYPE_KEY.string("battery")
// CPU
// Stability: development
export let hw_type_cpu = HW_TYPE_KEY.string("cpu")
// Disk controller
// Stability: development
export let hw_type_disk_controller = HW_TYPE_KEY.string("disk_controller")
// Enclosure
// Stability: development
export let hw_type_enclosure = HW_TYPE_KEY.string("enclosure")
// Fan
// Stability: development
export let hw_type_fan = HW_TYPE_KEY.string("fan")
// GPU
// Stability: development
export let hw_type_gpu = HW_TYPE_KEY.string("gpu")
// Logical disk
// Stability: development
export let hw_type_logical_disk = HW_TYPE_KEY.string("logical_disk")
// Memory
// Stability: development
export let hw_type_memory = HW_TYPE_KEY.string("memory")
// Network
// Stability: development
export let hw_type_network = HW_TYPE_KEY.string("network")
// Physical disk
// Stability: development
export let hw_type_physical_disk = HW_TYPE_KEY.string("physical_disk")
// Power supply
// Stability: development
export let hw_type_power_supply = HW_TYPE_KEY.string("power_supply")
// Tape drive
// Stability: development
export let hw_type_tape_drive = HW_TYPE_KEY.string("tape_drive")
// Temperature
// Stability: development
export let hw_type_temperature = HW_TYPE_KEY.string("temperature")
// Voltage
// Stability: development
export let hw_type_voltage = HW_TYPE_KEY.string("voltage")

// Namespace: ios
// IOSAppStateKey is the attribute Key conforming to the "ios.app.state"
// semantic conventions. It represents the this attribute represents the state
// of the application.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: The iOS lifecycle states are defined in the
// [UIApplicationDelegate documentation], and from which the `OS terminology`
// column values are derived.
//
// [UIApplicationDelegate documentation]: https://developer.apple.com/documentation/uikit/uiapplicationdelegate
export const IOS_APP_STATE_KEY = ("ios.app.state" as attribute::Key)

// Enum values for ios.app.state
// The app has become `active`. Associated with UIKit notification
// `applicationDidBecomeActive`.
//
// Stability: development
export let ios_app_state_active = IOS_APP_STATE_KEY.string("active")
// The app is now `inactive`. Associated with UIKit notification
// `applicationWillResignActive`.
//
// Stability: development
export let ios_app_state_inactive = IOS_APP_STATE_KEY.string("inactive")
// The app is now in the background. This value is associated with UIKit
// notification `applicationDidEnterBackground`.
//
// Stability: development
export let ios_app_state_background = IOS_APP_STATE_KEY.string("background")
// The app is now in the foreground. This value is associated with UIKit
// notification `applicationWillEnterForeground`.
//
// Stability: development
export let ios_app_state_foreground = IOS_APP_STATE_KEY.string("foreground")
// The app is about to terminate. Associated with UIKit notification
// `applicationWillTerminate`.
//
// Stability: development
export let ios_app_state_terminate = IOS_APP_STATE_KEY.string("terminate")

// Namespace: k8s
// K8SClusterNameKey is the attribute Key conforming to the "k8s.cluster.name"
// semantic conventions. It represents the name of the cluster.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry-cluster"
export const K8_S_CLUSTER_NAME_KEY = ("k8s.cluster.name" as attribute::Key)
// K8SClusterUIDKey is the attribute Key conforming to the "k8s.cluster.uid"
// semantic conventions. It represents a pseudo-ID for the cluster, set to the
// UID of the `kube-system` namespace.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "218fc5a9-a5f1-4b54-aa05-46717d0ab26d"
// Note: K8s doesn't have support for obtaining a cluster ID. If this is ever
// added, we will recommend collecting the `k8s.cluster.uid` through the
// official APIs. In the meantime, we are able to use the `uid` of the
// `kube-system` namespace as a proxy for cluster ID. Read on for the
// rationale.
//
// Every object created in a K8s cluster is assigned a distinct UID. The
// `kube-system` namespace is used by Kubernetes itself and will exist
// for the lifetime of the cluster. Using the `uid` of the `kube-system`
// namespace is a reasonable proxy for the K8s ClusterID as it will only
// change if the cluster is rebuilt. Furthermore, Kubernetes UIDs are
// UUIDs as standardized by
// [ISO/IEC 9834-8 and ITU-T X.667].
// Which states:
//
// > If generated according to one of the mechanisms defined in Rec.
// > ITU-T X.667 | ISO/IEC 9834-8, a UUID is either guaranteed to be
// > different from all other UUIDs generated before 3603 A.D., or is
// > extremely likely to be different (depending on the mechanism chosen).
//
// Therefore, UIDs between clusters should be extremely unlikely to
// conflict.
//
// [ISO/IEC 9834-8 and ITU-T X.667]: https://www.itu.int/ITU-T/studygroups/com17/oid.html
export const K8_S_CLUSTER_UID_KEY = ("k8s.cluster.uid" as attribute::Key)
// K8SContainerNameKey is the attribute Key conforming to the
// "k8s.container.name" semantic conventions. It represents the name of the
// Container from Pod specification, must be unique within a Pod. Container
// runtime usually uses different globally unique name (`container.name`).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "redis"
export const K8_S_CONTAINER_NAME_KEY = ("k8s.container.name" as attribute::Key)
// K8SContainerRestartCountKey is the attribute Key conforming to the
// "k8s.container.restart_count" semantic conventions. It represents the number
// of times the container was restarted. This attribute can be used to identify
// a particular container (running or stopped) within a container spec.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const K8_S_CONTAINER_RESTART_COUNT_KEY = ("k8s.container.restart_count" as attribute::Key)
// K8SContainerStatusLastTerminatedReasonKey is the attribute Key conforming to
// the "k8s.container.status.last_terminated_reason" semantic conventions. It
// represents the last terminated reason of the Container.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Evicted", "Error"
export const K8_S_CONTAINER_STATUS_LAST_TERMINATED_REASON_KEY = ("k8s.container.status.last_terminated_reason" as attribute::Key)
// K8SContainerStatusReasonKey is the attribute Key conforming to the
// "k8s.container.status.reason" semantic conventions. It represents the reason
// for the container state. Corresponds to the `reason` field of the:
// [K8s ContainerStateWaiting] or [K8s ContainerStateTerminated].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "ContainerCreating", "CrashLoopBackOff",
// "CreateContainerConfigError", "ErrImagePull", "ImagePullBackOff",
// "OOMKilled", "Completed", "Error", "ContainerCannotRun"
//
// [K8s ContainerStateWaiting]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#containerstatewaiting-v1-core
// [K8s ContainerStateTerminated]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#containerstateterminated-v1-core
export const K8_S_CONTAINER_STATUS_REASON_KEY = ("k8s.container.status.reason" as attribute::Key)
// K8SContainerStatusStateKey is the attribute Key conforming to the
// "k8s.container.status.state" semantic conventions. It represents the state of
// the container. [K8s ContainerState].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "terminated", "running", "waiting"
//
// [K8s ContainerState]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#containerstate-v1-core
export const K8_S_CONTAINER_STATUS_STATE_KEY = ("k8s.container.status.state" as attribute::Key)
// K8SCronJobNameKey is the attribute Key conforming to the "k8s.cronjob.name"
// semantic conventions. It represents the name of the CronJob.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_CRON_JOB_NAME_KEY = ("k8s.cronjob.name" as attribute::Key)
// K8SCronJobUIDKey is the attribute Key conforming to the "k8s.cronjob.uid"
// semantic conventions. It represents the UID of the CronJob.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_CRON_JOB_UID_KEY = ("k8s.cronjob.uid" as attribute::Key)
// K8SDaemonSetNameKey is the attribute Key conforming to the
// "k8s.daemonset.name" semantic conventions. It represents the name of the
// DaemonSet.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_DAEMON_SET_NAME_KEY = ("k8s.daemonset.name" as attribute::Key)
// K8SDaemonSetUIDKey is the attribute Key conforming to the "k8s.daemonset.uid"
// semantic conventions. It represents the UID of the DaemonSet.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_DAEMON_SET_UID_KEY = ("k8s.daemonset.uid" as attribute::Key)
// K8SDeploymentNameKey is the attribute Key conforming to the
// "k8s.deployment.name" semantic conventions. It represents the name of the
// Deployment.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_DEPLOYMENT_NAME_KEY = ("k8s.deployment.name" as attribute::Key)
// K8SDeploymentUIDKey is the attribute Key conforming to the
// "k8s.deployment.uid" semantic conventions. It represents the UID of the
// Deployment.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_DEPLOYMENT_UID_KEY = ("k8s.deployment.uid" as attribute::Key)
// K8SHPAMetricTypeKey is the attribute Key conforming to the
// "k8s.hpa.metric.type" semantic conventions. It represents the type of metric
// source for the horizontal pod autoscaler.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Resource", "ContainerResource"
// Note: This attribute reflects the `type` field of spec.metrics[] in the HPA.
export const K8_SHPA_METRIC_TYPE_KEY = ("k8s.hpa.metric.type" as attribute::Key)
// K8SHPANameKey is the attribute Key conforming to the "k8s.hpa.name" semantic
// conventions. It represents the name of the horizontal pod autoscaler.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_SHPA_NAME_KEY = ("k8s.hpa.name" as attribute::Key)
// K8SHPAScaletargetrefAPIVersionKey is the attribute Key conforming to the
// "k8s.hpa.scaletargetref.api_version" semantic conventions. It represents the
// API version of the target resource to scale for the HorizontalPodAutoscaler.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "apps/v1", "autoscaling/v2"
// Note: This maps to the `apiVersion` field in the `scaleTargetRef` of the HPA
// spec.
export const K8_SHPA_SCALETARGETREF_API_VERSION_KEY = ("k8s.hpa.scaletargetref.api_version" as attribute::Key)
// K8SHPAScaletargetrefKindKey is the attribute Key conforming to the
// "k8s.hpa.scaletargetref.kind" semantic conventions. It represents the kind of
// the target resource to scale for the HorizontalPodAutoscaler.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Deployment", "StatefulSet"
// Note: This maps to the `kind` field in the `scaleTargetRef` of the HPA spec.
export const K8_SHPA_SCALETARGETREF_KIND_KEY = ("k8s.hpa.scaletargetref.kind" as attribute::Key)
// K8SHPAScaletargetrefNameKey is the attribute Key conforming to the
// "k8s.hpa.scaletargetref.name" semantic conventions. It represents the name of
// the target resource to scale for the HorizontalPodAutoscaler.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-deployment", "my-statefulset"
// Note: This maps to the `name` field in the `scaleTargetRef` of the HPA spec.
export const K8_SHPA_SCALETARGETREF_NAME_KEY = ("k8s.hpa.scaletargetref.name" as attribute::Key)
// K8SHPAUIDKey is the attribute Key conforming to the "k8s.hpa.uid" semantic
// conventions. It represents the UID of the horizontal pod autoscaler.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_SHPAUID_KEY = ("k8s.hpa.uid" as attribute::Key)
// K8SHugepageSizeKey is the attribute Key conforming to the "k8s.hugepage.size"
// semantic conventions. It represents the size (identifier) of the K8s huge
// page.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2Mi"
export const K8_S_HUGEPAGE_SIZE_KEY = ("k8s.hugepage.size" as attribute::Key)
// K8SJobNameKey is the attribute Key conforming to the "k8s.job.name" semantic
// conventions. It represents the name of the Job.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_JOB_NAME_KEY = ("k8s.job.name" as attribute::Key)
// K8SJobUIDKey is the attribute Key conforming to the "k8s.job.uid" semantic
// conventions. It represents the UID of the Job.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_JOB_UID_KEY = ("k8s.job.uid" as attribute::Key)
// K8SNamespaceNameKey is the attribute Key conforming to the
// "k8s.namespace.name" semantic conventions. It represents the name of the
// namespace that the pod is running in.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "default"
export const K8_S_NAMESPACE_NAME_KEY = ("k8s.namespace.name" as attribute::Key)
// K8SNamespacePhaseKey is the attribute Key conforming to the
// "k8s.namespace.phase" semantic conventions. It represents the phase of the
// K8s namespace.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "active", "terminating"
// Note: This attribute aligns with the `phase` field of the
// [K8s NamespaceStatus]
//
// [K8s NamespaceStatus]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#namespacestatus-v1-core
export const K8_S_NAMESPACE_PHASE_KEY = ("k8s.namespace.phase" as attribute::Key)
// K8SNodeConditionStatusKey is the attribute Key conforming to the
// "k8s.node.condition.status" semantic conventions. It represents the status of
// the condition, one of True, False, Unknown.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "true", "false", "unknown"
// Note: This attribute aligns with the `status` field of the
// [NodeCondition]
//
// [NodeCondition]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#nodecondition-v1-core
export const K8_S_NODE_CONDITION_STATUS_KEY = ("k8s.node.condition.status" as attribute::Key)
// K8SNodeConditionTypeKey is the attribute Key conforming to the
// "k8s.node.condition.type" semantic conventions. It represents the condition
// type of a K8s Node.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Ready", "DiskPressure"
// Note: K8s Node conditions as described
// by [K8s documentation].
//
// This attribute aligns with the `type` field of the
// [NodeCondition]
//
// The set of possible values is not limited to those listed here. Managed
// Kubernetes environments,
// or custom controllers MAY introduce additional node condition types.
// When this occurs, the exact value as reported by the Kubernetes API SHOULD be
// used.
//
// [K8s documentation]: https://v1-32.docs.kubernetes.io/docs/reference/node/node-status/#condition
// [NodeCondition]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#nodecondition-v1-core
export const K8_S_NODE_CONDITION_TYPE_KEY = ("k8s.node.condition.type" as attribute::Key)
// K8SNodeNameKey is the attribute Key conforming to the "k8s.node.name"
// semantic conventions. It represents the name of the Node.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "node-1"
export const K8_S_NODE_NAME_KEY = ("k8s.node.name" as attribute::Key)
// K8SNodeUIDKey is the attribute Key conforming to the "k8s.node.uid" semantic
// conventions. It represents the UID of the Node.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1eb3a0c6-0477-4080-a9cb-0cb7db65c6a2"
export const K8_S_NODE_UID_KEY = ("k8s.node.uid" as attribute::Key)
// K8SPodNameKey is the attribute Key conforming to the "k8s.pod.name" semantic
// conventions. It represents the name of the Pod.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry-pod-autoconf"
export const K8_S_POD_NAME_KEY = ("k8s.pod.name" as attribute::Key)
// K8SPodUIDKey is the attribute Key conforming to the "k8s.pod.uid" semantic
// conventions. It represents the UID of the Pod.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_POD_UID_KEY = ("k8s.pod.uid" as attribute::Key)
// K8SReplicaSetNameKey is the attribute Key conforming to the
// "k8s.replicaset.name" semantic conventions. It represents the name of the
// ReplicaSet.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_REPLICA_SET_NAME_KEY = ("k8s.replicaset.name" as attribute::Key)
// K8SReplicaSetUIDKey is the attribute Key conforming to the
// "k8s.replicaset.uid" semantic conventions. It represents the UID of the
// ReplicaSet.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_REPLICA_SET_UID_KEY = ("k8s.replicaset.uid" as attribute::Key)
// K8SReplicationControllerNameKey is the attribute Key conforming to the
// "k8s.replicationcontroller.name" semantic conventions. It represents the name
// of the replication controller.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_REPLICATION_CONTROLLER_NAME_KEY = ("k8s.replicationcontroller.name" as attribute::Key)
// K8SReplicationControllerUIDKey is the attribute Key conforming to the
// "k8s.replicationcontroller.uid" semantic conventions. It represents the UID
// of the replication controller.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_REPLICATION_CONTROLLER_UID_KEY = ("k8s.replicationcontroller.uid" as attribute::Key)
// K8SResourceQuotaNameKey is the attribute Key conforming to the
// "k8s.resourcequota.name" semantic conventions. It represents the name of the
// resource quota.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_RESOURCE_QUOTA_NAME_KEY = ("k8s.resourcequota.name" as attribute::Key)
// K8SResourceQuotaResourceNameKey is the attribute Key conforming to the
// "k8s.resourcequota.resource_name" semantic conventions. It represents the
// name of the K8s resource a resource quota defines.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "count/replicationcontrollers"
// Note: The value for this attribute can be either the full
// `count/<resource>[.<group>]` string (e.g., count/deployments.apps,
// count/pods), or, for certain core Kubernetes resources, just the resource
// name (e.g., pods, services, configmaps). Both forms are supported by
// Kubernetes for object count quotas. See
// [Kubernetes Resource Quotas documentation] for more details.
//
// [Kubernetes Resource Quotas documentation]: https://kubernetes.io/docs/concepts/policy/resource-quotas/#object-count-quota
export const K8_S_RESOURCE_QUOTA_RESOURCE_NAME_KEY = ("k8s.resourcequota.resource_name" as attribute::Key)
// K8SResourceQuotaUIDKey is the attribute Key conforming to the
// "k8s.resourcequota.uid" semantic conventions. It represents the UID of the
// resource quota.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_RESOURCE_QUOTA_UID_KEY = ("k8s.resourcequota.uid" as attribute::Key)
// K8SStatefulSetNameKey is the attribute Key conforming to the
// "k8s.statefulset.name" semantic conventions. It represents the name of the
// StatefulSet.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "opentelemetry"
export const K8_S_STATEFUL_SET_NAME_KEY = ("k8s.statefulset.name" as attribute::Key)
// K8SStatefulSetUIDKey is the attribute Key conforming to the
// "k8s.statefulset.uid" semantic conventions. It represents the UID of the
// StatefulSet.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "275ecb36-5aa8-4c2a-9c47-d8bb681b9aff"
export const K8_S_STATEFUL_SET_UID_KEY = ("k8s.statefulset.uid" as attribute::Key)
// K8SStorageclassNameKey is the attribute Key conforming to the
// "k8s.storageclass.name" semantic conventions. It represents the name of K8s
// [StorageClass] object.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "gold.storageclass.storage.k8s.io"
//
// [StorageClass]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#storageclass-v1-storage-k8s-io
export const K8_S_STORAGECLASS_NAME_KEY = ("k8s.storageclass.name" as attribute::Key)
// K8SVolumeNameKey is the attribute Key conforming to the "k8s.volume.name"
// semantic conventions. It represents the name of the K8s volume.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "volume0"
export const K8_S_VOLUME_NAME_KEY = ("k8s.volume.name" as attribute::Key)
// K8SVolumeTypeKey is the attribute Key conforming to the "k8s.volume.type"
// semantic conventions. It represents the type of the K8s volume.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "emptyDir", "persistentVolumeClaim"
export const K8_S_VOLUME_TYPE_KEY = ("k8s.volume.type" as attribute::Key)

// K8SClusterName returns an attribute KeyValue conforming to the
// "k8s.cluster.name" semantic conventions. It represents the name of the
// cluster.
export function k8_s_cluster_name(val: string) -> attribute::KeyValue {
    return K8_S_CLUSTER_NAME_KEY.string(val)
}

// K8SClusterUID returns an attribute KeyValue conforming to the
// "k8s.cluster.uid" semantic conventions. It represents a pseudo-ID for the
// cluster, set to the UID of the `kube-system` namespace.
export function k8_s_cluster_uid(val: string) -> attribute::KeyValue {
    return K8_S_CLUSTER_UID_KEY.string(val)
}

// K8SContainerName returns an attribute KeyValue conforming to the
// "k8s.container.name" semantic conventions. It represents the name of the
// Container from Pod specification, must be unique within a Pod. Container
// runtime usually uses different globally unique name (`container.name`).
export function k8_s_container_name(val: string) -> attribute::KeyValue {
    return K8_S_CONTAINER_NAME_KEY.string(val)
}

// K8SContainerRestartCount returns an attribute KeyValue conforming to the
// "k8s.container.restart_count" semantic conventions. It represents the number
// of times the container was restarted. This attribute can be used to identify a
// particular container (running or stopped) within a container spec.
export function k8_s_container_restart_count(val: integer) -> attribute::KeyValue {
    return K8_S_CONTAINER_RESTART_COUNT_KEY.int(val)
}

// K8SContainerStatusLastTerminatedReason returns an attribute KeyValue
// conforming to the "k8s.container.status.last_terminated_reason" semantic
// conventions. It represents the last terminated reason of the Container.
export function k8_s_container_status_last_terminated_reason(val: string) -> attribute::KeyValue {
    return K8_S_CONTAINER_STATUS_LAST_TERMINATED_REASON_KEY.string(val)
}

// K8SCronJobAnnotation returns an attribute KeyValue conforming to the
// "k8s.cronjob.annotation" semantic conventions. It represents the cronjob
// annotation placed on the CronJob, the `<key>` being the annotation name, the
// value being the annotation value.
export function k8_s_cron_job_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.cronjob.annotation." + key, val)
}

// K8SCronJobLabel returns an attribute KeyValue conforming to the
// "k8s.cronjob.label" semantic conventions. It represents the label placed on
// the CronJob, the `<key>` being the label name, the value being the label
// value.
export function k8_s_cron_job_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.cronjob.label." + key, val)
}

// K8SCronJobName returns an attribute KeyValue conforming to the
// "k8s.cronjob.name" semantic conventions. It represents the name of the
// CronJob.
export function k8_s_cron_job_name(val: string) -> attribute::KeyValue {
    return K8_S_CRON_JOB_NAME_KEY.string(val)
}

// K8SCronJobUID returns an attribute KeyValue conforming to the
// "k8s.cronjob.uid" semantic conventions. It represents the UID of the CronJob.
export function k8_s_cron_job_uid(val: string) -> attribute::KeyValue {
    return K8_S_CRON_JOB_UID_KEY.string(val)
}

// K8SDaemonSetAnnotation returns an attribute KeyValue conforming to the
// "k8s.daemonset.annotation" semantic conventions. It represents the annotation
// placed on the DaemonSet, the `<key>` being the annotation name, the value
// being the annotation value, even if the value is empty.
export function k8_s_daemon_set_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.daemonset.annotation." + key, val)
}

// K8SDaemonSetLabel returns an attribute KeyValue conforming to the
// "k8s.daemonset.label" semantic conventions. It represents the label placed on
// the DaemonSet, the `<key>` being the label name, the value being the label
// value, even if the value is empty.
export function k8_s_daemon_set_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.daemonset.label." + key, val)
}

// K8SDaemonSetName returns an attribute KeyValue conforming to the
// "k8s.daemonset.name" semantic conventions. It represents the name of the
// DaemonSet.
export function k8_s_daemon_set_name(val: string) -> attribute::KeyValue {
    return K8_S_DAEMON_SET_NAME_KEY.string(val)
}

// K8SDaemonSetUID returns an attribute KeyValue conforming to the
// "k8s.daemonset.uid" semantic conventions. It represents the UID of the
// DaemonSet.
export function k8_s_daemon_set_uid(val: string) -> attribute::KeyValue {
    return K8_S_DAEMON_SET_UID_KEY.string(val)
}

// K8SDeploymentAnnotation returns an attribute KeyValue conforming to the
// "k8s.deployment.annotation" semantic conventions. It represents the annotation
// placed on the Deployment, the `<key>` being the annotation name, the value
// being the annotation value, even if the value is empty.
export function k8_s_deployment_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.deployment.annotation." + key, val)
}

// K8SDeploymentLabel returns an attribute KeyValue conforming to the
// "k8s.deployment.label" semantic conventions. It represents the label placed on
// the Deployment, the `<key>` being the label name, the value being the label
// value, even if the value is empty.
export function k8_s_deployment_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.deployment.label." + key, val)
}

// K8SDeploymentName returns an attribute KeyValue conforming to the
// "k8s.deployment.name" semantic conventions. It represents the name of the
// Deployment.
export function k8_s_deployment_name(val: string) -> attribute::KeyValue {
    return K8_S_DEPLOYMENT_NAME_KEY.string(val)
}

// K8SDeploymentUID returns an attribute KeyValue conforming to the
// "k8s.deployment.uid" semantic conventions. It represents the UID of the
// Deployment.
export function k8_s_deployment_uid(val: string) -> attribute::KeyValue {
    return K8_S_DEPLOYMENT_UID_KEY.string(val)
}

// K8SHPAMetricType returns an attribute KeyValue conforming to the
// "k8s.hpa.metric.type" semantic conventions. It represents the type of metric
// source for the horizontal pod autoscaler.
export function k8_shpa_metric_type(val: string) -> attribute::KeyValue {
    return K8_SHPA_METRIC_TYPE_KEY.string(val)
}

// K8SHPAName returns an attribute KeyValue conforming to the "k8s.hpa.name"
// semantic conventions. It represents the name of the horizontal pod autoscaler.
export function k8_shpa_name(val: string) -> attribute::KeyValue {
    return K8_SHPA_NAME_KEY.string(val)
}

// K8SHPAScaletargetrefAPIVersion returns an attribute KeyValue conforming to the
// "k8s.hpa.scaletargetref.api_version" semantic conventions. It represents the
// API version of the target resource to scale for the HorizontalPodAutoscaler.
export function k8_shpa_scaletargetref_api_version(val: string) -> attribute::KeyValue {
    return K8_SHPA_SCALETARGETREF_API_VERSION_KEY.string(val)
}

// K8SHPAScaletargetrefKind returns an attribute KeyValue conforming to the
// "k8s.hpa.scaletargetref.kind" semantic conventions. It represents the kind of
// the target resource to scale for the HorizontalPodAutoscaler.
export function k8_shpa_scaletargetref_kind(val: string) -> attribute::KeyValue {
    return K8_SHPA_SCALETARGETREF_KIND_KEY.string(val)
}

// K8SHPAScaletargetrefName returns an attribute KeyValue conforming to the
// "k8s.hpa.scaletargetref.name" semantic conventions. It represents the name of
// the target resource to scale for the HorizontalPodAutoscaler.
export function k8_shpa_scaletargetref_name(val: string) -> attribute::KeyValue {
    return K8_SHPA_SCALETARGETREF_NAME_KEY.string(val)
}

// K8SHPAUID returns an attribute KeyValue conforming to the "k8s.hpa.uid"
// semantic conventions. It represents the UID of the horizontal pod autoscaler.
export function k8_shpauid(val: string) -> attribute::KeyValue {
    return K8_SHPAUID_KEY.string(val)
}

// K8SHugepageSize returns an attribute KeyValue conforming to the
// "k8s.hugepage.size" semantic conventions. It represents the size (identifier)
// of the K8s huge page.
export function k8_s_hugepage_size(val: string) -> attribute::KeyValue {
    return K8_S_HUGEPAGE_SIZE_KEY.string(val)
}

// K8SJobAnnotation returns an attribute KeyValue conforming to the
// "k8s.job.annotation" semantic conventions. It represents the annotation placed
// on the Job, the `<key>` being the annotation name, the value being the
// annotation value, even if the value is empty.
export function k8_s_job_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.job.annotation." + key, val)
}

// K8SJobLabel returns an attribute KeyValue conforming to the "k8s.job.label"
// semantic conventions. It represents the label placed on the Job, the `<key>`
// being the label name, the value being the label value, even if the value is
// empty.
export function k8_s_job_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.job.label." + key, val)
}

// K8SJobName returns an attribute KeyValue conforming to the "k8s.job.name"
// semantic conventions. It represents the name of the Job.
export function k8_s_job_name(val: string) -> attribute::KeyValue {
    return K8_S_JOB_NAME_KEY.string(val)
}

// K8SJobUID returns an attribute KeyValue conforming to the "k8s.job.uid"
// semantic conventions. It represents the UID of the Job.
export function k8_s_job_uid(val: string) -> attribute::KeyValue {
    return K8_S_JOB_UID_KEY.string(val)
}

// K8SNamespaceAnnotation returns an attribute KeyValue conforming to the
// "k8s.namespace.annotation" semantic conventions. It represents the annotation
// placed on the Namespace, the `<key>` being the annotation name, the value
// being the annotation value, even if the value is empty.
export function k8_s_namespace_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.namespace.annotation." + key, val)
}

// K8SNamespaceLabel returns an attribute KeyValue conforming to the
// "k8s.namespace.label" semantic conventions. It represents the label placed on
// the Namespace, the `<key>` being the label name, the value being the label
// value, even if the value is empty.
export function k8_s_namespace_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.namespace.label." + key, val)
}

// K8SNamespaceName returns an attribute KeyValue conforming to the
// "k8s.namespace.name" semantic conventions. It represents the name of the
// namespace that the pod is running in.
export function k8_s_namespace_name(val: string) -> attribute::KeyValue {
    return K8_S_NAMESPACE_NAME_KEY.string(val)
}

// K8SNodeAnnotation returns an attribute KeyValue conforming to the
// "k8s.node.annotation" semantic conventions. It represents the annotation
// placed on the Node, the `<key>` being the annotation name, the value being the
// annotation value, even if the value is empty.
export function k8_s_node_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.node.annotation." + key, val)
}

// K8SNodeLabel returns an attribute KeyValue conforming to the "k8s.node.label"
// semantic conventions. It represents the label placed on the Node, the `<key>`
// being the label name, the value being the label value, even if the value is
// empty.
export function k8_s_node_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.node.label." + key, val)
}

// K8SNodeName returns an attribute KeyValue conforming to the "k8s.node.name"
// semantic conventions. It represents the name of the Node.
export function k8_s_node_name(val: string) -> attribute::KeyValue {
    return K8_S_NODE_NAME_KEY.string(val)
}

// K8SNodeUID returns an attribute KeyValue conforming to the "k8s.node.uid"
// semantic conventions. It represents the UID of the Node.
export function k8_s_node_uid(val: string) -> attribute::KeyValue {
    return K8_S_NODE_UID_KEY.string(val)
}

// K8SPodAnnotation returns an attribute KeyValue conforming to the
// "k8s.pod.annotation" semantic conventions. It represents the annotation placed
// on the Pod, the `<key>` being the annotation name, the value being the
// annotation value.
export function k8_s_pod_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.pod.annotation." + key, val)
}

// K8SPodLabel returns an attribute KeyValue conforming to the "k8s.pod.label"
// semantic conventions. It represents the label placed on the Pod, the `<key>`
// being the label name, the value being the label value.
export function k8_s_pod_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.pod.label." + key, val)
}

// K8SPodName returns an attribute KeyValue conforming to the "k8s.pod.name"
// semantic conventions. It represents the name of the Pod.
export function k8_s_pod_name(val: string) -> attribute::KeyValue {
    return K8_S_POD_NAME_KEY.string(val)
}

// K8SPodUID returns an attribute KeyValue conforming to the "k8s.pod.uid"
// semantic conventions. It represents the UID of the Pod.
export function k8_s_pod_uid(val: string) -> attribute::KeyValue {
    return K8_S_POD_UID_KEY.string(val)
}

// K8SReplicaSetAnnotation returns an attribute KeyValue conforming to the
// "k8s.replicaset.annotation" semantic conventions. It represents the annotation
// placed on the ReplicaSet, the `<key>` being the annotation name, the value
// being the annotation value, even if the value is empty.
export function k8_s_replica_set_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.replicaset.annotation." + key, val)
}

// K8SReplicaSetLabel returns an attribute KeyValue conforming to the
// "k8s.replicaset.label" semantic conventions. It represents the label placed on
// the ReplicaSet, the `<key>` being the label name, the value being the label
// value, even if the value is empty.
export function k8_s_replica_set_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.replicaset.label." + key, val)
}

// K8SReplicaSetName returns an attribute KeyValue conforming to the
// "k8s.replicaset.name" semantic conventions. It represents the name of the
// ReplicaSet.
export function k8_s_replica_set_name(val: string) -> attribute::KeyValue {
    return K8_S_REPLICA_SET_NAME_KEY.string(val)
}

// K8SReplicaSetUID returns an attribute KeyValue conforming to the
// "k8s.replicaset.uid" semantic conventions. It represents the UID of the
// ReplicaSet.
export function k8_s_replica_set_uid(val: string) -> attribute::KeyValue {
    return K8_S_REPLICA_SET_UID_KEY.string(val)
}

// K8SReplicationControllerName returns an attribute KeyValue conforming to the
// "k8s.replicationcontroller.name" semantic conventions. It represents the name
// of the replication controller.
export function k8_s_replication_controller_name(val: string) -> attribute::KeyValue {
    return K8_S_REPLICATION_CONTROLLER_NAME_KEY.string(val)
}

// K8SReplicationControllerUID returns an attribute KeyValue conforming to the
// "k8s.replicationcontroller.uid" semantic conventions. It represents the UID of
// the replication controller.
export function k8_s_replication_controller_uid(val: string) -> attribute::KeyValue {
    return K8_S_REPLICATION_CONTROLLER_UID_KEY.string(val)
}

// K8SResourceQuotaName returns an attribute KeyValue conforming to the
// "k8s.resourcequota.name" semantic conventions. It represents the name of the
// resource quota.
export function k8_s_resource_quota_name(val: string) -> attribute::KeyValue {
    return K8_S_RESOURCE_QUOTA_NAME_KEY.string(val)
}

// K8SResourceQuotaResourceName returns an attribute KeyValue conforming to the
// "k8s.resourcequota.resource_name" semantic conventions. It represents the name
// of the K8s resource a resource quota defines.
export function k8_s_resource_quota_resource_name(val: string) -> attribute::KeyValue {
    return K8_S_RESOURCE_QUOTA_RESOURCE_NAME_KEY.string(val)
}

// K8SResourceQuotaUID returns an attribute KeyValue conforming to the
// "k8s.resourcequota.uid" semantic conventions. It represents the UID of the
// resource quota.
export function k8_s_resource_quota_uid(val: string) -> attribute::KeyValue {
    return K8_S_RESOURCE_QUOTA_UID_KEY.string(val)
}

// K8SStatefulSetAnnotation returns an attribute KeyValue conforming to the
// "k8s.statefulset.annotation" semantic conventions. It represents the
// annotation placed on the StatefulSet, the `<key>` being the annotation name,
// the value being the annotation value, even if the value is empty.
export function k8_s_stateful_set_annotation(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.statefulset.annotation." + key, val)
}

// K8SStatefulSetLabel returns an attribute KeyValue conforming to the
// "k8s.statefulset.label" semantic conventions. It represents the label placed
// on the StatefulSet, the `<key>` being the label name, the value being the
// label value, even if the value is empty.
export function k8_s_stateful_set_label(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("k8s.statefulset.label." + key, val)
}

// K8SStatefulSetName returns an attribute KeyValue conforming to the
// "k8s.statefulset.name" semantic conventions. It represents the name of the
// StatefulSet.
export function k8_s_stateful_set_name(val: string) -> attribute::KeyValue {
    return K8_S_STATEFUL_SET_NAME_KEY.string(val)
}

// K8SStatefulSetUID returns an attribute KeyValue conforming to the
// "k8s.statefulset.uid" semantic conventions. It represents the UID of the
// StatefulSet.
export function k8_s_stateful_set_uid(val: string) -> attribute::KeyValue {
    return K8_S_STATEFUL_SET_UID_KEY.string(val)
}

// K8SStorageclassName returns an attribute KeyValue conforming to the
// "k8s.storageclass.name" semantic conventions. It represents the name of K8s
// [StorageClass] object.
//
// [StorageClass]: https://kubernetes.io/docs/reference/generated/kubernetes-api/v1.30/#storageclass-v1-storage-k8s-io
export function k8_s_storageclass_name(val: string) -> attribute::KeyValue {
    return K8_S_STORAGECLASS_NAME_KEY.string(val)
}

// K8SVolumeName returns an attribute KeyValue conforming to the
// "k8s.volume.name" semantic conventions. It represents the name of the K8s
// volume.
export function k8_s_volume_name(val: string) -> attribute::KeyValue {
    return K8_S_VOLUME_NAME_KEY.string(val)
}

// Enum values for k8s.container.status.reason
// The container is being created.
// Stability: development
export let k8_s_container_status_reason_container_creating = K8_S_CONTAINER_STATUS_REASON_KEY.string("ContainerCreating")
// The container is in a crash loop back off state.
// Stability: development
export let k8_s_container_status_reason_crash_loop_back_off = K8_S_CONTAINER_STATUS_REASON_KEY.string("CrashLoopBackOff")
// There was an error creating the container configuration.
// Stability: development
export let k8_s_container_status_reason_create_container_config_error = K8_S_CONTAINER_STATUS_REASON_KEY.string("CreateContainerConfigError")
// There was an error pulling the container image.
// Stability: development
export let k8_s_container_status_reason_err_image_pull = K8_S_CONTAINER_STATUS_REASON_KEY.string("ErrImagePull")
// The container image pull is in back off state.
// Stability: development
export let k8_s_container_status_reason_image_pull_back_off = K8_S_CONTAINER_STATUS_REASON_KEY.string("ImagePullBackOff")
// The container was killed due to out of memory.
// Stability: development
export let k8_s_container_status_reason_oom_killed = K8_S_CONTAINER_STATUS_REASON_KEY.string("OOMKilled")
// The container has completed execution.
// Stability: development
export let k8_s_container_status_reason_completed = K8_S_CONTAINER_STATUS_REASON_KEY.string("Completed")
// There was an error with the container.
// Stability: development
export let k8_s_container_status_reason_error = K8_S_CONTAINER_STATUS_REASON_KEY.string("Error")
// The container cannot run.
// Stability: development
export let k8_s_container_status_reason_container_cannot_run = K8_S_CONTAINER_STATUS_REASON_KEY.string("ContainerCannotRun")

// Enum values for k8s.container.status.state
// The container has terminated.
// Stability: development
export let k8_s_container_status_state_terminated = K8_S_CONTAINER_STATUS_STATE_KEY.string("terminated")
// The container is running.
// Stability: development
export let k8_s_container_status_state_running = K8_S_CONTAINER_STATUS_STATE_KEY.string("running")
// The container is waiting.
// Stability: development
export let k8_s_container_status_state_waiting = K8_S_CONTAINER_STATUS_STATE_KEY.string("waiting")

// Enum values for k8s.namespace.phase
// Active namespace phase as described by [K8s API]
// Stability: development
//
// [K8s API]: https://pkg.go.dev/k8s.io/api@v0.31.3/core/v1#NamespacePhase
export let k8_s_namespace_phase_active = K8_S_NAMESPACE_PHASE_KEY.string("active")
// Terminating namespace phase as described by [K8s API]
// Stability: development
//
// [K8s API]: https://pkg.go.dev/k8s.io/api@v0.31.3/core/v1#NamespacePhase
export let k8_s_namespace_phase_terminating = K8_S_NAMESPACE_PHASE_KEY.string("terminating")

// Enum values for k8s.node.condition.status
// condition_true
// Stability: development
export let k8_s_node_condition_status_condition_true = K8_S_NODE_CONDITION_STATUS_KEY.string("true")
// condition_false
// Stability: development
export let k8_s_node_condition_status_condition_false = K8_S_NODE_CONDITION_STATUS_KEY.string("false")
// condition_unknown
// Stability: development
export let k8_s_node_condition_status_condition_unknown = K8_S_NODE_CONDITION_STATUS_KEY.string("unknown")

// Enum values for k8s.node.condition.type
// The node is healthy and ready to accept pods
// Stability: development
export let k8_s_node_condition_type_ready = K8_S_NODE_CONDITION_TYPE_KEY.string("Ready")
// Pressure exists on the disk size—that is, if the disk capacity is low
// Stability: development
export let k8_s_node_condition_type_disk_pressure = K8_S_NODE_CONDITION_TYPE_KEY.string("DiskPressure")
// Pressure exists on the node memory—that is, if the node memory is low
// Stability: development
export let k8_s_node_condition_type_memory_pressure = K8_S_NODE_CONDITION_TYPE_KEY.string("MemoryPressure")
// Pressure exists on the processes—that is, if there are too many processes
// on the node
// Stability: development
export let k8_s_node_condition_type_pid_pressure = K8_S_NODE_CONDITION_TYPE_KEY.string("PIDPressure")
// The network for the node is not correctly configured
// Stability: development
export let k8_s_node_condition_type_network_unavailable = K8_S_NODE_CONDITION_TYPE_KEY.string("NetworkUnavailable")

// Enum values for k8s.volume.type
// A [persistentVolumeClaim] volume
// Stability: development
//
// [persistentVolumeClaim]: https://v1-30.docs.kubernetes.io/docs/concepts/storage/volumes/#persistentvolumeclaim
export let k8_s_volume_type_persistent_volume_claim = K8_S_VOLUME_TYPE_KEY.string("persistentVolumeClaim")
// A [configMap] volume
// Stability: development
//
// [configMap]: https://v1-30.docs.kubernetes.io/docs/concepts/storage/volumes/#configmap
export let k8_s_volume_type_config_map = K8_S_VOLUME_TYPE_KEY.string("configMap")
// A [downwardAPI] volume
// Stability: development
//
// [downwardAPI]: https://v1-30.docs.kubernetes.io/docs/concepts/storage/volumes/#downwardapi
export let k8_s_volume_type_downward_api = K8_S_VOLUME_TYPE_KEY.string("downwardAPI")
// An [emptyDir] volume
// Stability: development
//
// [emptyDir]: https://v1-30.docs.kubernetes.io/docs/concepts/storage/volumes/#emptydir
export let k8_s_volume_type_empty_dir = K8_S_VOLUME_TYPE_KEY.string("emptyDir")
// A [secret] volume
// Stability: development
//
// [secret]: https://v1-30.docs.kubernetes.io/docs/concepts/storage/volumes/#secret
export let k8_s_volume_type_secret = K8_S_VOLUME_TYPE_KEY.string("secret")
// A [local] volume
// Stability: development
//
// [local]: https://v1-30.docs.kubernetes.io/docs/concepts/storage/volumes/#local
export let k8_s_volume_type_local = K8_S_VOLUME_TYPE_KEY.string("local")

// Namespace: linux
// LinuxMemorySlabStateKey is the attribute Key conforming to the
// "linux.memory.slab.state" semantic conventions. It represents the Linux Slab
// memory state.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "reclaimable", "unreclaimable"
export const LINUX_MEMORY_SLAB_STATE_KEY = ("linux.memory.slab.state" as attribute::Key)

// Enum values for linux.memory.slab.state
// reclaimable
// Stability: development
export let linux_memory_slab_state_reclaimable = LINUX_MEMORY_SLAB_STATE_KEY.string("reclaimable")
// unreclaimable
// Stability: development
export let linux_memory_slab_state_unreclaimable = LINUX_MEMORY_SLAB_STATE_KEY.string("unreclaimable")

// Namespace: log
// LogFileNameKey is the attribute Key conforming to the "log.file.name"
// semantic conventions. It represents the basename of the file.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "audit.log"
export const LOG_FILE_NAME_KEY = ("log.file.name" as attribute::Key)
// LogFileNameResolvedKey is the attribute Key conforming to the
// "log.file.name_resolved" semantic conventions. It represents the basename of
// the file, with symlinks resolved.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "uuid.log"
export const LOG_FILE_NAME_RESOLVED_KEY = ("log.file.name_resolved" as attribute::Key)
// LogFilePathKey is the attribute Key conforming to the "log.file.path"
// semantic conventions. It represents the full path to the file.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/var/log/mysql/audit.log"
export const LOG_FILE_PATH_KEY = ("log.file.path" as attribute::Key)
// LogFilePathResolvedKey is the attribute Key conforming to the
// "log.file.path_resolved" semantic conventions. It represents the full path to
// the file, with symlinks resolved.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/var/lib/docker/uuid.log"
export const LOG_FILE_PATH_RESOLVED_KEY = ("log.file.path_resolved" as attribute::Key)
// LogIostreamKey is the attribute Key conforming to the "log.iostream" semantic
// conventions. It represents the stream associated with the log. See below for
// a list of well-known values.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const LOG_IOSTREAM_KEY = ("log.iostream" as attribute::Key)
// LogRecordOriginalKey is the attribute Key conforming to the
// "log.record.original" semantic conventions. It represents the complete
// original Log Record.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "77 <86>1 2015-08-06T21:58:59.694Z 192.168.2.133 inactive - - -
// Something happened", "[INFO] 8/3/24 12:34:56 Something happened"
// Note: This value MAY be added when processing a Log Record which was
// originally transmitted as a string or equivalent data type AND the Body field
// of the Log Record does not contain the same value. (e.g. a syslog or a log
// record read from a file.)
export const LOG_RECORD_ORIGINAL_KEY = ("log.record.original" as attribute::Key)
// LogRecordUIDKey is the attribute Key conforming to the "log.record.uid"
// semantic conventions. It represents a unique identifier for the Log Record.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "01ARZ3NDEKTSV4RRFFQ69G5FAV"
// Note: If an id is provided, other log records with the same id will be
// considered duplicates and can be removed safely. This means, that two
// distinguishable log records MUST have different values.
// The id MAY be an
// [Universally Unique Lexicographically Sortable Identifier (ULID)], but other
// identifiers (e.g. UUID) may be used as needed.
//
// [Universally Unique Lexicographically Sortable Identifier (ULID)]: https://github.com/ulid/spec
export const LOG_RECORD_UID_KEY = ("log.record.uid" as attribute::Key)

// LogFileName returns an attribute KeyValue conforming to the "log.file.name"
// semantic conventions. It represents the basename of the file.
export function log_file_name(val: string) -> attribute::KeyValue {
    return LOG_FILE_NAME_KEY.string(val)
}

// LogFileNameResolved returns an attribute KeyValue conforming to the
// "log.file.name_resolved" semantic conventions. It represents the basename of
// the file, with symlinks resolved.
export function log_file_name_resolved(val: string) -> attribute::KeyValue {
    return LOG_FILE_NAME_RESOLVED_KEY.string(val)
}

// LogFilePath returns an attribute KeyValue conforming to the "log.file.path"
// semantic conventions. It represents the full path to the file.
export function log_file_path(val: string) -> attribute::KeyValue {
    return LOG_FILE_PATH_KEY.string(val)
}

// LogFilePathResolved returns an attribute KeyValue conforming to the
// "log.file.path_resolved" semantic conventions. It represents the full path to
// the file, with symlinks resolved.
export function log_file_path_resolved(val: string) -> attribute::KeyValue {
    return LOG_FILE_PATH_RESOLVED_KEY.string(val)
}

// LogRecordOriginal returns an attribute KeyValue conforming to the
// "log.record.original" semantic conventions. It represents the complete
// original Log Record.
export function log_record_original(val: string) -> attribute::KeyValue {
    return LOG_RECORD_ORIGINAL_KEY.string(val)
}

// LogRecordUID returns an attribute KeyValue conforming to the "log.record.uid"
// semantic conventions. It represents a unique identifier for the Log Record.
export function log_record_uid(val: string) -> attribute::KeyValue {
    return LOG_RECORD_UID_KEY.string(val)
}

// Enum values for log.iostream
// Logs from stdout stream
// Stability: development
export let log_iostream_stdout = LOG_IOSTREAM_KEY.string("stdout")
// Events from stderr stream
// Stability: development
export let log_iostream_stderr = LOG_IOSTREAM_KEY.string("stderr")

// Namespace: mainframe
// MainframeLparNameKey is the attribute Key conforming to the
// "mainframe.lpar.name" semantic conventions. It represents the name of the
// logical partition that hosts a systems with a mainframe operating system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "LPAR01"
export const MAINFRAME_LPAR_NAME_KEY = ("mainframe.lpar.name" as attribute::Key)

// MainframeLparName returns an attribute KeyValue conforming to the
// "mainframe.lpar.name" semantic conventions. It represents the name of the
// logical partition that hosts a systems with a mainframe operating system.
export function mainframe_lpar_name(val: string) -> attribute::KeyValue {
    return MAINFRAME_LPAR_NAME_KEY.string(val)
}

// Namespace: messaging
// MessagingBatchMessageCountKey is the attribute Key conforming to the
// "messaging.batch.message_count" semantic conventions. It represents the
// number of messages sent, received, or processed in the scope of the batching
// operation.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 0, 1, 2
// Note: Instrumentations SHOULD NOT set `messaging.batch.message_count` on
// spans that operate with a single message. When a messaging client library
// supports both batch and single-message API for the same operation,
// instrumentations SHOULD use `messaging.batch.message_count` for batching APIs
// and SHOULD NOT use it for single-message APIs.
export const MESSAGING_BATCH_MESSAGE_COUNT_KEY = ("messaging.batch.message_count" as attribute::Key)
// MessagingClientIDKey is the attribute Key conforming to the
// "messaging.client.id" semantic conventions. It represents a unique identifier
// for the client that consumes or produces a message.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "client-5", "myhost@8742@s8083jm"
export const MESSAGING_CLIENT_ID_KEY = ("messaging.client.id" as attribute::Key)
// MessagingConsumerGroupNameKey is the attribute Key conforming to the
// "messaging.consumer.group.name" semantic conventions. It represents the name
// of the consumer group with which a consumer is associated.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-group", "indexer"
// Note: Semantic conventions for individual messaging systems SHOULD document
// whether `messaging.consumer.group.name` is applicable and what it means in
// the context of that system.
export const MESSAGING_CONSUMER_GROUP_NAME_KEY = ("messaging.consumer.group.name" as attribute::Key)
// MessagingDestinationAnonymousKey is the attribute Key conforming to the
// "messaging.destination.anonymous" semantic conventions. It represents a
// boolean that is true if the message destination is anonymous (could be
// unnamed or have auto-generated name).
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const MESSAGING_DESTINATION_ANONYMOUS_KEY = ("messaging.destination.anonymous" as attribute::Key)
// MessagingDestinationNameKey is the attribute Key conforming to the
// "messaging.destination.name" semantic conventions. It represents the message
// destination name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "MyQueue", "MyTopic"
// Note: Destination name SHOULD uniquely identify a specific queue, topic or
// other entity within the broker. If
// the broker doesn't have such notion, the destination name SHOULD uniquely
// identify the broker.
export const MESSAGING_DESTINATION_NAME_KEY = ("messaging.destination.name" as attribute::Key)
// MessagingDestinationPartitionIDKey is the attribute Key conforming to the
// "messaging.destination.partition.id" semantic conventions. It represents the
// identifier of the partition messages are sent to or received from, unique
// within the `messaging.destination.name`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1
export const MESSAGING_DESTINATION_PARTITION_ID_KEY = ("messaging.destination.partition.id" as attribute::Key)
// MessagingDestinationSubscriptionNameKey is the attribute Key conforming to
// the "messaging.destination.subscription.name" semantic conventions. It
// represents the name of the destination subscription from which a message is
// consumed.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "subscription-a"
// Note: Semantic conventions for individual messaging systems SHOULD document
// whether `messaging.destination.subscription.name` is applicable and what it
// means in the context of that system.
export const MESSAGING_DESTINATION_SUBSCRIPTION_NAME_KEY = ("messaging.destination.subscription.name" as attribute::Key)
// MessagingDestinationTemplateKey is the attribute Key conforming to the
// "messaging.destination.template" semantic conventions. It represents the low
// cardinality representation of the messaging destination name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/customers/{customerId}"
// Note: Destination names could be constructed from templates. An example would
// be a destination name involving a user name or product id. Although the
// destination name in this case is of high cardinality, the underlying template
// is of low cardinality and can be effectively used for grouping and
// aggregation.
export const MESSAGING_DESTINATION_TEMPLATE_KEY = ("messaging.destination.template" as attribute::Key)
// MessagingDestinationTemporaryKey is the attribute Key conforming to the
// "messaging.destination.temporary" semantic conventions. It represents a
// boolean that is true if the message destination is temporary and might not
// exist anymore after messages are processed.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const MESSAGING_DESTINATION_TEMPORARY_KEY = ("messaging.destination.temporary" as attribute::Key)
// MessagingEventHubsMessageEnqueuedTimeKey is the attribute Key conforming to
// the "messaging.eventhubs.message.enqueued_time" semantic conventions. It
// represents the UTC epoch seconds at which the message has been accepted and
// stored in the entity.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_EVENT_HUBS_MESSAGE_ENQUEUED_TIME_KEY = ("messaging.eventhubs.message.enqueued_time" as attribute::Key)
// MessagingGCPPubSubMessageAckDeadlineKey is the attribute Key conforming to
// the "messaging.gcp_pubsub.message.ack_deadline" semantic conventions. It
// represents the ack deadline in seconds set for the modify ack deadline
// request.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_GCP_PUB_SUB_MESSAGE_ACK_DEADLINE_KEY = ("messaging.gcp_pubsub.message.ack_deadline" as attribute::Key)
// MessagingGCPPubSubMessageAckIDKey is the attribute Key conforming to the
// "messaging.gcp_pubsub.message.ack_id" semantic conventions. It represents the
// ack id for a given message.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: ack_id
export const MESSAGING_GCP_PUB_SUB_MESSAGE_ACK_ID_KEY = ("messaging.gcp_pubsub.message.ack_id" as attribute::Key)
// MessagingGCPPubSubMessageDeliveryAttemptKey is the attribute Key conforming
// to the "messaging.gcp_pubsub.message.delivery_attempt" semantic conventions.
// It represents the delivery attempt for a given message.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_GCP_PUB_SUB_MESSAGE_DELIVERY_ATTEMPT_KEY = ("messaging.gcp_pubsub.message.delivery_attempt" as attribute::Key)
// MessagingGCPPubSubMessageOrderingKeyKey is the attribute Key conforming to
// the "messaging.gcp_pubsub.message.ordering_key" semantic conventions. It
// represents the ordering key for a given message. If the attribute is not
// present, the message does not have an ordering key.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: ordering_key
export const MESSAGING_GCP_PUB_SUB_MESSAGE_ORDERING_KEY_KEY = ("messaging.gcp_pubsub.message.ordering_key" as attribute::Key)
// MessagingKafkaMessageKeyKey is the attribute Key conforming to the
// "messaging.kafka.message.key" semantic conventions. It represents the message
// keys in Kafka are used for grouping alike messages to ensure they're
// processed on the same partition. They differ from `messaging.message.id` in
// that they're not unique. If the key is `null`, the attribute MUST NOT be set.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: myKey
// Note: If the key type is not string, it's string representation has to be
// supplied for the attribute. If the key has no unambiguous, canonical string
// form, don't include its value.
export const MESSAGING_KAFKA_MESSAGE_KEY_KEY = ("messaging.kafka.message.key" as attribute::Key)
// MessagingKafkaMessageTombstoneKey is the attribute Key conforming to the
// "messaging.kafka.message.tombstone" semantic conventions. It represents a
// boolean that is true if the message is a tombstone.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const MESSAGING_KAFKA_MESSAGE_TOMBSTONE_KEY = ("messaging.kafka.message.tombstone" as attribute::Key)
// MessagingKafkaOffsetKey is the attribute Key conforming to the
// "messaging.kafka.offset" semantic conventions. It represents the offset of a
// record in the corresponding Kafka partition.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_KAFKA_OFFSET_KEY = ("messaging.kafka.offset" as attribute::Key)
// MessagingMessageBodySizeKey is the attribute Key conforming to the
// "messaging.message.body.size" semantic conventions. It represents the size of
// the message body in bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Note: This can refer to both the compressed or uncompressed body size. If
// both sizes are known, the uncompressed
// body size should be used.
export const MESSAGING_MESSAGE_BODY_SIZE_KEY = ("messaging.message.body.size" as attribute::Key)
// MessagingMessageConversationIDKey is the attribute Key conforming to the
// "messaging.message.conversation_id" semantic conventions. It represents the
// conversation ID identifying the conversation to which the message belongs,
// represented as a string. Sometimes called "Correlation ID".
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: MyConversationId
export const MESSAGING_MESSAGE_CONVERSATION_ID_KEY = ("messaging.message.conversation_id" as attribute::Key)
// MessagingMessageEnvelopeSizeKey is the attribute Key conforming to the
// "messaging.message.envelope.size" semantic conventions. It represents the
// size of the message body and metadata in bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Note: This can refer to both the compressed or uncompressed size. If both
// sizes are known, the uncompressed
// size should be used.
export const MESSAGING_MESSAGE_ENVELOPE_SIZE_KEY = ("messaging.message.envelope.size" as attribute::Key)
// MessagingMessageIDKey is the attribute Key conforming to the
// "messaging.message.id" semantic conventions. It represents a value used by
// the messaging system as an identifier for the message, represented as a
// string.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 452a7c7c7c7048c2f887f61572b18fc2
export const MESSAGING_MESSAGE_ID_KEY = ("messaging.message.id" as attribute::Key)
// MessagingOperationNameKey is the attribute Key conforming to the
// "messaging.operation.name" semantic conventions. It represents the
// system-specific name of the messaging operation.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "ack", "nack", "send"
export const MESSAGING_OPERATION_NAME_KEY = ("messaging.operation.name" as attribute::Key)
// MessagingOperationTypeKey is the attribute Key conforming to the
// "messaging.operation.type" semantic conventions. It represents a string
// identifying the type of the messaging operation.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: If a custom value is used, it MUST be of low cardinality.
export const MESSAGING_OPERATION_TYPE_KEY = ("messaging.operation.type" as attribute::Key)
// MessagingRabbitMQDestinationRoutingKeyKey is the attribute Key conforming to
// the "messaging.rabbitmq.destination.routing_key" semantic conventions. It
// represents the rabbitMQ message routing key.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: myKey
export const MESSAGING_RABBIT_MQ_DESTINATION_ROUTING_KEY_KEY = ("messaging.rabbitmq.destination.routing_key" as attribute::Key)
// MessagingRabbitMQMessageDeliveryTagKey is the attribute Key conforming to the
// "messaging.rabbitmq.message.delivery_tag" semantic conventions. It represents
// the rabbitMQ message delivery tag.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_RABBIT_MQ_MESSAGE_DELIVERY_TAG_KEY = ("messaging.rabbitmq.message.delivery_tag" as attribute::Key)
// MessagingRocketMQConsumptionModelKey is the attribute Key conforming to the
// "messaging.rocketmq.consumption_model" semantic conventions. It represents
// the model of message consumption. This only applies to consumer spans.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const MESSAGING_ROCKET_MQ_CONSUMPTION_MODEL_KEY = ("messaging.rocketmq.consumption_model" as attribute::Key)
// MessagingRocketMQMessageDelayTimeLevelKey is the attribute Key conforming to
// the "messaging.rocketmq.message.delay_time_level" semantic conventions. It
// represents the delay time level for delay message, which determines the
// message delay time.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_ROCKET_MQ_MESSAGE_DELAY_TIME_LEVEL_KEY = ("messaging.rocketmq.message.delay_time_level" as attribute::Key)
// MessagingRocketMQMessageDeliveryTimestampKey is the attribute Key conforming
// to the "messaging.rocketmq.message.delivery_timestamp" semantic conventions.
// It represents the timestamp in milliseconds that the delay message is
// expected to be delivered to consumer.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_ROCKET_MQ_MESSAGE_DELIVERY_TIMESTAMP_KEY = ("messaging.rocketmq.message.delivery_timestamp" as attribute::Key)
// MessagingRocketMQMessageGroupKey is the attribute Key conforming to the
// "messaging.rocketmq.message.group" semantic conventions. It represents the it
// is essential for FIFO message. Messages that belong to the same message group
// are always processed one by one within the same consumer group.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: myMessageGroup
export const MESSAGING_ROCKET_MQ_MESSAGE_GROUP_KEY = ("messaging.rocketmq.message.group" as attribute::Key)
// MessagingRocketMQMessageKeysKey is the attribute Key conforming to the
// "messaging.rocketmq.message.keys" semantic conventions. It represents the
// key(s) of message, another way to mark message besides message id.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "keyA", "keyB"
export const MESSAGING_ROCKET_MQ_MESSAGE_KEYS_KEY = ("messaging.rocketmq.message.keys" as attribute::Key)
// MessagingRocketMQMessageTagKey is the attribute Key conforming to the
// "messaging.rocketmq.message.tag" semantic conventions. It represents the
// secondary classifier of message besides topic.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: tagA
export const MESSAGING_ROCKET_MQ_MESSAGE_TAG_KEY = ("messaging.rocketmq.message.tag" as attribute::Key)
// MessagingRocketMQMessageTypeKey is the attribute Key conforming to the
// "messaging.rocketmq.message.type" semantic conventions. It represents the
// type of message.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const MESSAGING_ROCKET_MQ_MESSAGE_TYPE_KEY = ("messaging.rocketmq.message.type" as attribute::Key)
// MessagingRocketMQNamespaceKey is the attribute Key conforming to the
// "messaging.rocketmq.namespace" semantic conventions. It represents the
// namespace of RocketMQ resources, resources in different namespaces are
// individual.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: myNamespace
export const MESSAGING_ROCKET_MQ_NAMESPACE_KEY = ("messaging.rocketmq.namespace" as attribute::Key)
// MessagingServiceBusDispositionStatusKey is the attribute Key conforming to
// the "messaging.servicebus.disposition_status" semantic conventions. It
// represents the describes the [settlement type].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [settlement type]: https://learn.microsoft.com/azure/service-bus-messaging/message-transfers-locks-settlement#peeklock
export const MESSAGING_SERVICE_BUS_DISPOSITION_STATUS_KEY = ("messaging.servicebus.disposition_status" as attribute::Key)
// MessagingServiceBusMessageDeliveryCountKey is the attribute Key conforming to
// the "messaging.servicebus.message.delivery_count" semantic conventions. It
// represents the number of deliveries that have been attempted for this
// message.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_SERVICE_BUS_MESSAGE_DELIVERY_COUNT_KEY = ("messaging.servicebus.message.delivery_count" as attribute::Key)
// MessagingServiceBusMessageEnqueuedTimeKey is the attribute Key conforming to
// the "messaging.servicebus.message.enqueued_time" semantic conventions. It
// represents the UTC epoch seconds at which the message has been accepted and
// stored in the entity.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const MESSAGING_SERVICE_BUS_MESSAGE_ENQUEUED_TIME_KEY = ("messaging.servicebus.message.enqueued_time" as attribute::Key)
// MessagingSystemKey is the attribute Key conforming to the "messaging.system"
// semantic conventions. It represents the messaging system as identified by the
// client instrumentation.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: The actual messaging system may differ from the one known by the
// client. For example, when using Kafka client libraries to communicate with
// Azure Event Hubs, the `messaging.system` is set to `kafka` based on the
// instrumentation's best knowledge.
export const MESSAGING_SYSTEM_KEY = ("messaging.system" as attribute::Key)

// MessagingBatchMessageCount returns an attribute KeyValue conforming to the
// "messaging.batch.message_count" semantic conventions. It represents the number
// of messages sent, received, or processed in the scope of the batching
// operation.
export function messaging_batch_message_count(val: integer) -> attribute::KeyValue {
    return MESSAGING_BATCH_MESSAGE_COUNT_KEY.int(val)
}

// MessagingClientID returns an attribute KeyValue conforming to the
// "messaging.client.id" semantic conventions. It represents a unique identifier
// for the client that consumes or produces a message.
export function messaging_client_id(val: string) -> attribute::KeyValue {
    return MESSAGING_CLIENT_ID_KEY.string(val)
}

// MessagingConsumerGroupName returns an attribute KeyValue conforming to the
// "messaging.consumer.group.name" semantic conventions. It represents the name
// of the consumer group with which a consumer is associated.
export function messaging_consumer_group_name(val: string) -> attribute::KeyValue {
    return MESSAGING_CONSUMER_GROUP_NAME_KEY.string(val)
}

// MessagingDestinationAnonymous returns an attribute KeyValue conforming to the
// "messaging.destination.anonymous" semantic conventions. It represents a
// boolean that is true if the message destination is anonymous (could be unnamed
// or have auto-generated name).
export function messaging_destination_anonymous(val: boolean) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_ANONYMOUS_KEY.bool(val)
}

// MessagingDestinationName returns an attribute KeyValue conforming to the
// "messaging.destination.name" semantic conventions. It represents the message
// destination name.
export function messaging_destination_name(val: string) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_NAME_KEY.string(val)
}

// MessagingDestinationPartitionID returns an attribute KeyValue conforming to
// the "messaging.destination.partition.id" semantic conventions. It represents
// the identifier of the partition messages are sent to or received from, unique
// within the `messaging.destination.name`.
export function messaging_destination_partition_id(val: string) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_PARTITION_ID_KEY.string(val)
}

// MessagingDestinationSubscriptionName returns an attribute KeyValue conforming
// to the "messaging.destination.subscription.name" semantic conventions. It
// represents the name of the destination subscription from which a message is
// consumed.
export function messaging_destination_subscription_name(val: string) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_SUBSCRIPTION_NAME_KEY.string(val)
}

// MessagingDestinationTemplate returns an attribute KeyValue conforming to the
// "messaging.destination.template" semantic conventions. It represents the low
// cardinality representation of the messaging destination name.
export function messaging_destination_template(val: string) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_TEMPLATE_KEY.string(val)
}

// MessagingDestinationTemporary returns an attribute KeyValue conforming to the
// "messaging.destination.temporary" semantic conventions. It represents a
// boolean that is true if the message destination is temporary and might not
// exist anymore after messages are processed.
export function messaging_destination_temporary(val: boolean) -> attribute::KeyValue {
    return MESSAGING_DESTINATION_TEMPORARY_KEY.bool(val)
}

// MessagingEventHubsMessageEnqueuedTime returns an attribute KeyValue conforming
// to the "messaging.eventhubs.message.enqueued_time" semantic conventions. It
// represents the UTC epoch seconds at which the message has been accepted and
// stored in the entity.
export function messaging_event_hubs_message_enqueued_time(val: integer) -> attribute::KeyValue {
    return MESSAGING_EVENT_HUBS_MESSAGE_ENQUEUED_TIME_KEY.int(val)
}

// MessagingGCPPubSubMessageAckDeadline returns an attribute KeyValue conforming
// to the "messaging.gcp_pubsub.message.ack_deadline" semantic conventions. It
// represents the ack deadline in seconds set for the modify ack deadline
// request.
export function messaging_gcp_pub_sub_message_ack_deadline(val: integer) -> attribute::KeyValue {
    return MESSAGING_GCP_PUB_SUB_MESSAGE_ACK_DEADLINE_KEY.int(val)
}

// MessagingGCPPubSubMessageAckID returns an attribute KeyValue conforming to the
// "messaging.gcp_pubsub.message.ack_id" semantic conventions. It represents the
// ack id for a given message.
export function messaging_gcp_pub_sub_message_ack_id(val: string) -> attribute::KeyValue {
    return MESSAGING_GCP_PUB_SUB_MESSAGE_ACK_ID_KEY.string(val)
}

// MessagingGCPPubSubMessageDeliveryAttempt returns an attribute KeyValue
// conforming to the "messaging.gcp_pubsub.message.delivery_attempt" semantic
// conventions. It represents the delivery attempt for a given message.
export function messaging_gcp_pub_sub_message_delivery_attempt(val: integer) -> attribute::KeyValue {
    return MESSAGING_GCP_PUB_SUB_MESSAGE_DELIVERY_ATTEMPT_KEY.int(val)
}

// MessagingGCPPubSubMessageOrderingKey returns an attribute KeyValue conforming
// to the "messaging.gcp_pubsub.message.ordering_key" semantic conventions. It
// represents the ordering key for a given message. If the attribute is not
// present, the message does not have an ordering key.
export function messaging_gcp_pub_sub_message_ordering_key(val: string) -> attribute::KeyValue {
    return MESSAGING_GCP_PUB_SUB_MESSAGE_ORDERING_KEY_KEY.string(val)
}

// MessagingKafkaMessageKey returns an attribute KeyValue conforming to the
// "messaging.kafka.message.key" semantic conventions. It represents the message
// keys in Kafka are used for grouping alike messages to ensure they're processed
// on the same partition. They differ from `messaging.message.id` in that they're
// not unique. If the key is `null`, the attribute MUST NOT be set.
export function messaging_kafka_message_key(val: string) -> attribute::KeyValue {
    return MESSAGING_KAFKA_MESSAGE_KEY_KEY.string(val)
}

// MessagingKafkaMessageTombstone returns an attribute KeyValue conforming to the
// "messaging.kafka.message.tombstone" semantic conventions. It represents a
// boolean that is true if the message is a tombstone.
export function messaging_kafka_message_tombstone(val: boolean) -> attribute::KeyValue {
    return MESSAGING_KAFKA_MESSAGE_TOMBSTONE_KEY.bool(val)
}

// MessagingKafkaOffset returns an attribute KeyValue conforming to the
// "messaging.kafka.offset" semantic conventions. It represents the offset of a
// record in the corresponding Kafka partition.
export function messaging_kafka_offset(val: integer) -> attribute::KeyValue {
    return MESSAGING_KAFKA_OFFSET_KEY.int(val)
}

// MessagingMessageBodySize returns an attribute KeyValue conforming to the
// "messaging.message.body.size" semantic conventions. It represents the size of
// the message body in bytes.
export function messaging_message_body_size(val: integer) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_BODY_SIZE_KEY.int(val)
}

// MessagingMessageConversationID returns an attribute KeyValue conforming to the
// "messaging.message.conversation_id" semantic conventions. It represents the
// conversation ID identifying the conversation to which the message belongs,
// represented as a string. Sometimes called "Correlation ID".
export function messaging_message_conversation_id(val: string) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_CONVERSATION_ID_KEY.string(val)
}

// MessagingMessageEnvelopeSize returns an attribute KeyValue conforming to the
// "messaging.message.envelope.size" semantic conventions. It represents the size
// of the message body and metadata in bytes.
export function messaging_message_envelope_size(val: integer) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_ENVELOPE_SIZE_KEY.int(val)
}

// MessagingMessageID returns an attribute KeyValue conforming to the
// "messaging.message.id" semantic conventions. It represents a value used by the
// messaging system as an identifier for the message, represented as a string.
export function messaging_message_id(val: string) -> attribute::KeyValue {
    return MESSAGING_MESSAGE_ID_KEY.string(val)
}

// MessagingOperationName returns an attribute KeyValue conforming to the
// "messaging.operation.name" semantic conventions. It represents the
// system-specific name of the messaging operation.
export function messaging_operation_name(val: string) -> attribute::KeyValue {
    return MESSAGING_OPERATION_NAME_KEY.string(val)
}

// MessagingRabbitMQDestinationRoutingKey returns an attribute KeyValue
// conforming to the "messaging.rabbitmq.destination.routing_key" semantic
// conventions. It represents the rabbitMQ message routing key.
export function messaging_rabbit_mq_destination_routing_key(val: string) -> attribute::KeyValue {
    return MESSAGING_RABBIT_MQ_DESTINATION_ROUTING_KEY_KEY.string(val)
}

// MessagingRabbitMQMessageDeliveryTag returns an attribute KeyValue conforming
// to the "messaging.rabbitmq.message.delivery_tag" semantic conventions. It
// represents the rabbitMQ message delivery tag.
export function messaging_rabbit_mq_message_delivery_tag(val: integer) -> attribute::KeyValue {
    return MESSAGING_RABBIT_MQ_MESSAGE_DELIVERY_TAG_KEY.int(val)
}

// MessagingRocketMQMessageDelayTimeLevel returns an attribute KeyValue
// conforming to the "messaging.rocketmq.message.delay_time_level" semantic
// conventions. It represents the delay time level for delay message, which
// determines the message delay time.
export function messaging_rocket_mq_message_delay_time_level(val: integer) -> attribute::KeyValue {
    return MESSAGING_ROCKET_MQ_MESSAGE_DELAY_TIME_LEVEL_KEY.int(val)
}

// MessagingRocketMQMessageDeliveryTimestamp returns an attribute KeyValue
// conforming to the "messaging.rocketmq.message.delivery_timestamp" semantic
// conventions. It represents the timestamp in milliseconds that the delay
// message is expected to be delivered to consumer.
export function messaging_rocket_mq_message_delivery_timestamp(val: integer) -> attribute::KeyValue {
    return MESSAGING_ROCKET_MQ_MESSAGE_DELIVERY_TIMESTAMP_KEY.int(val)
}

// MessagingRocketMQMessageGroup returns an attribute KeyValue conforming to the
// "messaging.rocketmq.message.group" semantic conventions. It represents the it
// is essential for FIFO message. Messages that belong to the same message group
// are always processed one by one within the same consumer group.
export function messaging_rocket_mq_message_group(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKET_MQ_MESSAGE_GROUP_KEY.string(val)
}

// MessagingRocketMQMessageKeys returns an attribute KeyValue conforming to the
// "messaging.rocketmq.message.keys" semantic conventions. It represents the
// key(s) of message, another way to mark message besides message id.
export function messaging_rocket_mq_message_keys(val: [string]...) -> attribute::KeyValue {
    return MESSAGING_ROCKET_MQ_MESSAGE_KEYS_KEY.string_slice(val)
}

// MessagingRocketMQMessageTag returns an attribute KeyValue conforming to the
// "messaging.rocketmq.message.tag" semantic conventions. It represents the
// secondary classifier of message besides topic.
export function messaging_rocket_mq_message_tag(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKET_MQ_MESSAGE_TAG_KEY.string(val)
}

// MessagingRocketMQNamespace returns an attribute KeyValue conforming to the
// "messaging.rocketmq.namespace" semantic conventions. It represents the
// namespace of RocketMQ resources, resources in different namespaces are
// individual.
export function messaging_rocket_mq_namespace(val: string) -> attribute::KeyValue {
    return MESSAGING_ROCKET_MQ_NAMESPACE_KEY.string(val)
}

// MessagingServiceBusMessageDeliveryCount returns an attribute KeyValue
// conforming to the "messaging.servicebus.message.delivery_count" semantic
// conventions. It represents the number of deliveries that have been attempted
// for this message.
export function messaging_service_bus_message_delivery_count(val: integer) -> attribute::KeyValue {
    return MESSAGING_SERVICE_BUS_MESSAGE_DELIVERY_COUNT_KEY.int(val)
}

// MessagingServiceBusMessageEnqueuedTime returns an attribute KeyValue
// conforming to the "messaging.servicebus.message.enqueued_time" semantic
// conventions. It represents the UTC epoch seconds at which the message has been
// accepted and stored in the entity.
export function messaging_service_bus_message_enqueued_time(val: integer) -> attribute::KeyValue {
    return MESSAGING_SERVICE_BUS_MESSAGE_ENQUEUED_TIME_KEY.int(val)
}

// Enum values for messaging.operation.type
// A message is created. "Create" spans always refer to a single message and are
// used to provide a unique creation context for messages in batch sending
// scenarios.
//
// Stability: development
export let messaging_operation_type_create = MESSAGING_OPERATION_TYPE_KEY.string("create")
// One or more messages are provided for sending to an intermediary. If a single
// message is sent, the context of the "Send" span can be used as the creation
// context and no "Create" span needs to be created.
//
// Stability: development
export let messaging_operation_type_send = MESSAGING_OPERATION_TYPE_KEY.string("send")
// One or more messages are requested by a consumer. This operation refers to
// pull-based scenarios, where consumers explicitly call methods of messaging
// SDKs to receive messages.
//
// Stability: development
export let messaging_operation_type_receive = MESSAGING_OPERATION_TYPE_KEY.string("receive")
// One or more messages are processed by a consumer.
//
// Stability: development
export let messaging_operation_type_process = MESSAGING_OPERATION_TYPE_KEY.string("process")
// One or more messages are settled.
//
// Stability: development
export let messaging_operation_type_settle = MESSAGING_OPERATION_TYPE_KEY.string("settle")

// Enum values for messaging.rocketmq.consumption_model
// Clustering consumption model
// Stability: development
export let messaging_rocket_mq_consumption_model_clustering = MESSAGING_ROCKET_MQ_CONSUMPTION_MODEL_KEY.string("clustering")
// Broadcasting consumption model
// Stability: development
export let messaging_rocket_mq_consumption_model_broadcasting = MESSAGING_ROCKET_MQ_CONSUMPTION_MODEL_KEY.string("broadcasting")

// Enum values for messaging.rocketmq.message.type
// Normal message
// Stability: development
export let messaging_rocket_mq_message_type_normal = MESSAGING_ROCKET_MQ_MESSAGE_TYPE_KEY.string("normal")
// FIFO message
// Stability: development
export let messaging_rocket_mq_message_type_fifo = MESSAGING_ROCKET_MQ_MESSAGE_TYPE_KEY.string("fifo")
// Delay message
// Stability: development
export let messaging_rocket_mq_message_type_delay = MESSAGING_ROCKET_MQ_MESSAGE_TYPE_KEY.string("delay")
// Transaction message
// Stability: development
export let messaging_rocket_mq_message_type_transaction = MESSAGING_ROCKET_MQ_MESSAGE_TYPE_KEY.string("transaction")

// Enum values for messaging.servicebus.disposition_status
// Message is completed
// Stability: development
export let messaging_service_bus_disposition_status_complete = MESSAGING_SERVICE_BUS_DISPOSITION_STATUS_KEY.string("complete")
// Message is abandoned
// Stability: development
export let messaging_service_bus_disposition_status_abandon = MESSAGING_SERVICE_BUS_DISPOSITION_STATUS_KEY.string("abandon")
// Message is sent to dead letter queue
// Stability: development
export let messaging_service_bus_disposition_status_dead_letter = MESSAGING_SERVICE_BUS_DISPOSITION_STATUS_KEY.string("dead_letter")
// Message is deferred
// Stability: development
export let messaging_service_bus_disposition_status_defer = MESSAGING_SERVICE_BUS_DISPOSITION_STATUS_KEY.string("defer")

// Enum values for messaging.system
// Apache ActiveMQ
// Stability: development
export let messaging_system_active_mq = MESSAGING_SYSTEM_KEY.string("activemq")
// Amazon Simple Notification Service (SNS)
// Stability: development
export let messaging_system_awssns = MESSAGING_SYSTEM_KEY.string("aws.sns")
// Amazon Simple Queue Service (SQS)
// Stability: development
export let messaging_system_awssqs = MESSAGING_SYSTEM_KEY.string("aws_sqs")
// Azure Event Grid
// Stability: development
export let messaging_system_event_grid = MESSAGING_SYSTEM_KEY.string("eventgrid")
// Azure Event Hubs
// Stability: development
export let messaging_system_event_hubs = MESSAGING_SYSTEM_KEY.string("eventhubs")
// Azure Service Bus
// Stability: development
export let messaging_system_service_bus = MESSAGING_SYSTEM_KEY.string("servicebus")
// Google Cloud Pub/Sub
// Stability: development
export let messaging_system_gcp_pub_sub = MESSAGING_SYSTEM_KEY.string("gcp_pubsub")
// Java Message Service
// Stability: development
export let messaging_system_jms = MESSAGING_SYSTEM_KEY.string("jms")
// Apache Kafka
// Stability: development
export let messaging_system_kafka = MESSAGING_SYSTEM_KEY.string("kafka")
// RabbitMQ
// Stability: development
export let messaging_system_rabbit_mq = MESSAGING_SYSTEM_KEY.string("rabbitmq")
// Apache RocketMQ
// Stability: development
export let messaging_system_rocket_mq = MESSAGING_SYSTEM_KEY.string("rocketmq")
// Apache Pulsar
// Stability: development
export let messaging_system_pulsar = MESSAGING_SYSTEM_KEY.string("pulsar")

// Namespace: network
// NetworkCarrierICCKey is the attribute Key conforming to the
// "network.carrier.icc" semantic conventions. It represents the ISO 3166-1
// alpha-2 2-character country code associated with the mobile carrier network.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: DE
export const NETWORK_CARRIER_ICC_KEY = ("network.carrier.icc" as attribute::Key)
// NetworkCarrierMCCKey is the attribute Key conforming to the
// "network.carrier.mcc" semantic conventions. It represents the mobile carrier
// country code.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 310
export const NETWORK_CARRIER_MCC_KEY = ("network.carrier.mcc" as attribute::Key)
// NetworkCarrierMNCKey is the attribute Key conforming to the
// "network.carrier.mnc" semantic conventions. It represents the mobile carrier
// network code.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 001
export const NETWORK_CARRIER_MNC_KEY = ("network.carrier.mnc" as attribute::Key)
// NetworkCarrierNameKey is the attribute Key conforming to the
// "network.carrier.name" semantic conventions. It represents the name of the
// mobile carrier.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: sprint
export const NETWORK_CARRIER_NAME_KEY = ("network.carrier.name" as attribute::Key)
// NetworkConnectionStateKey is the attribute Key conforming to the
// "network.connection.state" semantic conventions. It represents the state of
// network connection.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "close_wait"
// Note: Connection states are defined as part of the [rfc9293]
//
// [rfc9293]: https://datatracker.ietf.org/doc/html/rfc9293#section-3.3.2
export const NETWORK_CONNECTION_STATE_KEY = ("network.connection.state" as attribute::Key)
// NetworkConnectionSubtypeKey is the attribute Key conforming to the
// "network.connection.subtype" semantic conventions. It represents the this
// describes more details regarding the connection.type. It may be the type of
// cell technology connection, but it could be used for describing details about
// a wifi connection.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: LTE
export const NETWORK_CONNECTION_SUBTYPE_KEY = ("network.connection.subtype" as attribute::Key)
// NetworkConnectionTypeKey is the attribute Key conforming to the
// "network.connection.type" semantic conventions. It represents the internet
// connection type.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: wifi
export const NETWORK_CONNECTION_TYPE_KEY = ("network.connection.type" as attribute::Key)
// NetworkInterfaceNameKey is the attribute Key conforming to the
// "network.interface.name" semantic conventions. It represents the network
// interface name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "lo", "eth0"
export const NETWORK_INTERFACE_NAME_KEY = ("network.interface.name" as attribute::Key)
// NetworkIODirectionKey is the attribute Key conforming to the
// "network.io.direction" semantic conventions. It represents the network IO
// operation direction.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "transmit"
export const NETWORK_IO_DIRECTION_KEY = ("network.io.direction" as attribute::Key)
// NetworkLocalAddressKey is the attribute Key conforming to the
// "network.local.address" semantic conventions. It represents the local address
// of the network connection - IP address or Unix domain socket name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "10.1.2.80", "/tmp/my.sock"
export const NETWORK_LOCAL_ADDRESS_KEY = ("network.local.address" as attribute::Key)
// NetworkLocalPortKey is the attribute Key conforming to the
// "network.local.port" semantic conventions. It represents the local port
// number of the network connection.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: 65123
export const NETWORK_LOCAL_PORT_KEY = ("network.local.port" as attribute::Key)
// NetworkPeerAddressKey is the attribute Key conforming to the
// "network.peer.address" semantic conventions. It represents the peer address
// of the network connection - IP address or Unix domain socket name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "10.1.2.80", "/tmp/my.sock"
export const NETWORK_PEER_ADDRESS_KEY = ("network.peer.address" as attribute::Key)
// NetworkPeerPortKey is the attribute Key conforming to the "network.peer.port"
// semantic conventions. It represents the peer port number of the network
// connection.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: 65123
export const NETWORK_PEER_PORT_KEY = ("network.peer.port" as attribute::Key)
// NetworkProtocolNameKey is the attribute Key conforming to the
// "network.protocol.name" semantic conventions. It represents the
// [OSI application layer] or non-OSI equivalent.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "amqp", "http", "mqtt"
// Note: The value SHOULD be normalized to lowercase.
//
// [OSI application layer]: https://wikipedia.org/wiki/Application_layer
export const NETWORK_PROTOCOL_NAME_KEY = ("network.protocol.name" as attribute::Key)
// NetworkProtocolVersionKey is the attribute Key conforming to the
// "network.protocol.version" semantic conventions. It represents the actual
// version of the protocol used for network communication.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "1.1", "2"
// Note: If protocol version is subject to negotiation (for example using [ALPN]
// ), this attribute SHOULD be set to the negotiated version. If the actual
// protocol version is not known, this attribute SHOULD NOT be set.
//
// [ALPN]: https://www.rfc-editor.org/rfc/rfc7301.html
export const NETWORK_PROTOCOL_VERSION_KEY = ("network.protocol.version" as attribute::Key)
// NetworkTransportKey is the attribute Key conforming to the
// "network.transport" semantic conventions. It represents the
// [OSI transport layer] or [inter-process communication method].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "tcp", "udp"
// Note: The value SHOULD be normalized to lowercase.
//
// Consider always setting the transport when setting a port number, since
// a port number is ambiguous without knowing the transport. For example
// different processes could be listening on TCP port 12345 and UDP port 12345.
//
// [OSI transport layer]: https://wikipedia.org/wiki/Transport_layer
// [inter-process communication method]: https://wikipedia.org/wiki/Inter-process_communication
export const NETWORK_TRANSPORT_KEY = ("network.transport" as attribute::Key)
// NetworkTypeKey is the attribute Key conforming to the "network.type" semantic
// conventions. It represents the [OSI network layer] or non-OSI equivalent.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "ipv4", "ipv6"
// Note: The value SHOULD be normalized to lowercase.
//
// [OSI network layer]: https://wikipedia.org/wiki/Network_layer
export const NETWORK_TYPE_KEY = ("network.type" as attribute::Key)

// NetworkCarrierICC returns an attribute KeyValue conforming to the
// "network.carrier.icc" semantic conventions. It represents the ISO 3166-1
// alpha-2 2-character country code associated with the mobile carrier network.
export function network_carrier_icc(val: string) -> attribute::KeyValue {
    return NETWORK_CARRIER_ICC_KEY.string(val)
}

// NetworkCarrierMCC returns an attribute KeyValue conforming to the
// "network.carrier.mcc" semantic conventions. It represents the mobile carrier
// country code.
export function network_carrier_mcc(val: string) -> attribute::KeyValue {
    return NETWORK_CARRIER_MCC_KEY.string(val)
}

// NetworkCarrierMNC returns an attribute KeyValue conforming to the
// "network.carrier.mnc" semantic conventions. It represents the mobile carrier
// network code.
export function network_carrier_mnc(val: string) -> attribute::KeyValue {
    return NETWORK_CARRIER_MNC_KEY.string(val)
}

// NetworkCarrierName returns an attribute KeyValue conforming to the
// "network.carrier.name" semantic conventions. It represents the name of the
// mobile carrier.
export function network_carrier_name(val: string) -> attribute::KeyValue {
    return NETWORK_CARRIER_NAME_KEY.string(val)
}

// NetworkInterfaceName returns an attribute KeyValue conforming to the
// "network.interface.name" semantic conventions. It represents the network
// interface name.
export function network_interface_name(val: string) -> attribute::KeyValue {
    return NETWORK_INTERFACE_NAME_KEY.string(val)
}

// NetworkLocalAddress returns an attribute KeyValue conforming to the
// "network.local.address" semantic conventions. It represents the local address
// of the network connection - IP address or Unix domain socket name.
export function network_local_address(val: string) -> attribute::KeyValue {
    return NETWORK_LOCAL_ADDRESS_KEY.string(val)
}

// NetworkLocalPort returns an attribute KeyValue conforming to the
// "network.local.port" semantic conventions. It represents the local port number
// of the network connection.
export function network_local_port(val: integer) -> attribute::KeyValue {
    return NETWORK_LOCAL_PORT_KEY.int(val)
}

// NetworkPeerAddress returns an attribute KeyValue conforming to the
// "network.peer.address" semantic conventions. It represents the peer address of
// the network connection - IP address or Unix domain socket name.
export function network_peer_address(val: string) -> attribute::KeyValue {
    return NETWORK_PEER_ADDRESS_KEY.string(val)
}

// NetworkPeerPort returns an attribute KeyValue conforming to the
// "network.peer.port" semantic conventions. It represents the peer port number
// of the network connection.
export function network_peer_port(val: integer) -> attribute::KeyValue {
    return NETWORK_PEER_PORT_KEY.int(val)
}

// NetworkProtocolName returns an attribute KeyValue conforming to the
// "network.protocol.name" semantic conventions. It represents the
// [OSI application layer] or non-OSI equivalent.
//
// [OSI application layer]: https://wikipedia.org/wiki/Application_layer
export function network_protocol_name(val: string) -> attribute::KeyValue {
    return NETWORK_PROTOCOL_NAME_KEY.string(val)
}

// NetworkProtocolVersion returns an attribute KeyValue conforming to the
// "network.protocol.version" semantic conventions. It represents the actual
// version of the protocol used for network communication.
export function network_protocol_version(val: string) -> attribute::KeyValue {
    return NETWORK_PROTOCOL_VERSION_KEY.string(val)
}

// Enum values for network.connection.state
// closed
// Stability: development
export let network_connection_state_closed = NETWORK_CONNECTION_STATE_KEY.string("closed")
// close_wait
// Stability: development
export let network_connection_state_close_wait = NETWORK_CONNECTION_STATE_KEY.string("close_wait")
// closing
// Stability: development
export let network_connection_state_closing = NETWORK_CONNECTION_STATE_KEY.string("closing")
// established
// Stability: development
export let network_connection_state_established = NETWORK_CONNECTION_STATE_KEY.string("established")
// fin_wait_1
// Stability: development
export let network_connection_state_fin_wait1 = NETWORK_CONNECTION_STATE_KEY.string("fin_wait_1")
// fin_wait_2
// Stability: development
export let network_connection_state_fin_wait2 = NETWORK_CONNECTION_STATE_KEY.string("fin_wait_2")
// last_ack
// Stability: development
export let network_connection_state_last_ack = NETWORK_CONNECTION_STATE_KEY.string("last_ack")
// listen
// Stability: development
export let network_connection_state_listen = NETWORK_CONNECTION_STATE_KEY.string("listen")
// syn_received
// Stability: development
export let network_connection_state_syn_received = NETWORK_CONNECTION_STATE_KEY.string("syn_received")
// syn_sent
// Stability: development
export let network_connection_state_syn_sent = NETWORK_CONNECTION_STATE_KEY.string("syn_sent")
// time_wait
// Stability: development
export let network_connection_state_time_wait = NETWORK_CONNECTION_STATE_KEY.string("time_wait")

// Enum values for network.connection.subtype
// GPRS
// Stability: development
export let network_connection_subtype_gprs = NETWORK_CONNECTION_SUBTYPE_KEY.string("gprs")
// EDGE
// Stability: development
export let network_connection_subtype_edge = NETWORK_CONNECTION_SUBTYPE_KEY.string("edge")
// UMTS
// Stability: development
export let network_connection_subtype_umts = NETWORK_CONNECTION_SUBTYPE_KEY.string("umts")
// CDMA
// Stability: development
export let network_connection_subtype_cdma = NETWORK_CONNECTION_SUBTYPE_KEY.string("cdma")
// EVDO Rel. 0
// Stability: development
export let network_connection_subtype_evdo0 = NETWORK_CONNECTION_SUBTYPE_KEY.string("evdo_0")
// EVDO Rev. A
// Stability: development
export let network_connection_subtype_evdo_a = NETWORK_CONNECTION_SUBTYPE_KEY.string("evdo_a")
// CDMA2000 1XRTT
// Stability: development
export let network_connection_subtype_cdma20001xrtt = NETWORK_CONNECTION_SUBTYPE_KEY.string("cdma2000_1xrtt")
// HSDPA
// Stability: development
export let network_connection_subtype_hsdpa = NETWORK_CONNECTION_SUBTYPE_KEY.string("hsdpa")
// HSUPA
// Stability: development
export let network_connection_subtype_hsupa = NETWORK_CONNECTION_SUBTYPE_KEY.string("hsupa")
// HSPA
// Stability: development
export let network_connection_subtype_hspa = NETWORK_CONNECTION_SUBTYPE_KEY.string("hspa")
// IDEN
// Stability: development
export let network_connection_subtype_iden = NETWORK_CONNECTION_SUBTYPE_KEY.string("iden")
// EVDO Rev. B
// Stability: development
export let network_connection_subtype_evdo_b = NETWORK_CONNECTION_SUBTYPE_KEY.string("evdo_b")
// LTE
// Stability: development
export let network_connection_subtype_lte = NETWORK_CONNECTION_SUBTYPE_KEY.string("lte")
// EHRPD
// Stability: development
export let network_connection_subtype_ehrpd = NETWORK_CONNECTION_SUBTYPE_KEY.string("ehrpd")
// HSPAP
// Stability: development
export let network_connection_subtype_hspap = NETWORK_CONNECTION_SUBTYPE_KEY.string("hspap")
// GSM
// Stability: development
export let network_connection_subtype_gsm = NETWORK_CONNECTION_SUBTYPE_KEY.string("gsm")
// TD-SCDMA
// Stability: development
export let network_connection_subtype_td_scdma = NETWORK_CONNECTION_SUBTYPE_KEY.string("td_scdma")
// IWLAN
// Stability: development
export let network_connection_subtype_iwlan = NETWORK_CONNECTION_SUBTYPE_KEY.string("iwlan")
// 5G NR (New Radio)
// Stability: development
export let network_connection_subtype_nr = NETWORK_CONNECTION_SUBTYPE_KEY.string("nr")
// 5G NRNSA (New Radio Non-Standalone)
// Stability: development
export let network_connection_subtype_nrnsa = NETWORK_CONNECTION_SUBTYPE_KEY.string("nrnsa")
// LTE CA
// Stability: development
export let network_connection_subtype_lte_ca = NETWORK_CONNECTION_SUBTYPE_KEY.string("lte_ca")

// Enum values for network.connection.type
// wifi
// Stability: development
export let network_connection_type_wifi = NETWORK_CONNECTION_TYPE_KEY.string("wifi")
// wired
// Stability: development
export let network_connection_type_wired = NETWORK_CONNECTION_TYPE_KEY.string("wired")
// cell
// Stability: development
export let network_connection_type_cell = NETWORK_CONNECTION_TYPE_KEY.string("cell")
// unavailable
// Stability: development
export let network_connection_type_unavailable = NETWORK_CONNECTION_TYPE_KEY.string("unavailable")
// unknown
// Stability: development
export let network_connection_type_unknown = NETWORK_CONNECTION_TYPE_KEY.string("unknown")

// Enum values for network.io.direction
// transmit
// Stability: development
export let network_io_direction_transmit = NETWORK_IO_DIRECTION_KEY.string("transmit")
// receive
// Stability: development
export let network_io_direction_receive = NETWORK_IO_DIRECTION_KEY.string("receive")

// Enum values for network.transport
// TCP
// Stability: stable
export let network_transport_tcp = NETWORK_TRANSPORT_KEY.string("tcp")
// UDP
// Stability: stable
export let network_transport_udp = NETWORK_TRANSPORT_KEY.string("udp")
// Named or anonymous pipe.
// Stability: stable
export let network_transport_pipe = NETWORK_TRANSPORT_KEY.string("pipe")
// Unix domain socket
// Stability: stable
export let network_transport_unix = NETWORK_TRANSPORT_KEY.string("unix")
// QUIC
// Stability: stable
export let network_transport_quic = NETWORK_TRANSPORT_KEY.string("quic")

// Enum values for network.type
// IPv4
// Stability: stable
export let network_type_i_pv4 = NETWORK_TYPE_KEY.string("ipv4")
// IPv6
// Stability: stable
export let network_type_i_pv6 = NETWORK_TYPE_KEY.string("ipv6")

// Namespace: oci
// OCIManifestDigestKey is the attribute Key conforming to the
// "oci.manifest.digest" semantic conventions. It represents the digest of the
// OCI image manifest. For container images specifically is the digest by which
// the container image is known.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "sha256:e4ca62c0d62f3e886e684806dfe9d4e0cda60d54986898173c1083856cfda0f4"
// Note: Follows [OCI Image Manifest Specification], and specifically the
// [Digest property].
// An example can be found in [Example Image Manifest].
//
// [OCI Image Manifest Specification]: https://github.com/opencontainers/image-spec/blob/main/manifest.md
// [Digest property]: https://github.com/opencontainers/image-spec/blob/main/descriptor.md#digests
// [Example Image Manifest]: https://github.com/opencontainers/image-spec/blob/main/manifest.md#example-image-manifest
export const OCI_MANIFEST_DIGEST_KEY = ("oci.manifest.digest" as attribute::Key)

// OCIManifestDigest returns an attribute KeyValue conforming to the
// "oci.manifest.digest" semantic conventions. It represents the digest of the
// OCI image manifest. For container images specifically is the digest by which
// the container image is known.
export function oci_manifest_digest(val: string) -> attribute::KeyValue {
    return OCI_MANIFEST_DIGEST_KEY.string(val)
}

// Namespace: openai
// OpenAIRequestServiceTierKey is the attribute Key conforming to the
// "openai.request.service_tier" semantic conventions. It represents the service
// tier requested. May be a specific tier, default, or auto.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "auto", "default"
export const OPEN_AI_REQUEST_SERVICE_TIER_KEY = ("openai.request.service_tier" as attribute::Key)
// OpenAIResponseServiceTierKey is the attribute Key conforming to the
// "openai.response.service_tier" semantic conventions. It represents the
// service tier used for the response.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "scale", "default"
export const OPEN_AI_RESPONSE_SERVICE_TIER_KEY = ("openai.response.service_tier" as attribute::Key)
// OpenAIResponseSystemFingerprintKey is the attribute Key conforming to the
// "openai.response.system_fingerprint" semantic conventions. It represents a
// fingerprint to track any eventual change in the Generative AI environment.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "fp_44709d6fcb"
export const OPEN_AI_RESPONSE_SYSTEM_FINGERPRINT_KEY = ("openai.response.system_fingerprint" as attribute::Key)

// OpenAIResponseServiceTier returns an attribute KeyValue conforming to the
// "openai.response.service_tier" semantic conventions. It represents the service
// tier used for the response.
export function open_ai_response_service_tier(val: string) -> attribute::KeyValue {
    return OPEN_AI_RESPONSE_SERVICE_TIER_KEY.string(val)
}

// OpenAIResponseSystemFingerprint returns an attribute KeyValue conforming to
// the "openai.response.system_fingerprint" semantic conventions. It represents a
// fingerprint to track any eventual change in the Generative AI environment.
export function open_ai_response_system_fingerprint(val: string) -> attribute::KeyValue {
    return OPEN_AI_RESPONSE_SYSTEM_FINGERPRINT_KEY.string(val)
}

// Enum values for openai.request.service_tier
// The system will utilize scale tier credits until they are exhausted.
// Stability: development
export let open_ai_request_service_tier_auto = OPEN_AI_REQUEST_SERVICE_TIER_KEY.string("auto")
// The system will utilize the default scale tier.
// Stability: development
export let open_ai_request_service_tier_default = OPEN_AI_REQUEST_SERVICE_TIER_KEY.string("default")

// Namespace: opentracing
// OpenTracingRefTypeKey is the attribute Key conforming to the
// "opentracing.ref_type" semantic conventions. It represents the parent-child
// Reference type.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: The causal relationship between a child Span and a parent Span.
export const OPEN_TRACING_REF_TYPE_KEY = ("opentracing.ref_type" as attribute::Key)

// Enum values for opentracing.ref_type
// The parent Span depends on the child Span in some capacity
// Stability: development
export let open_tracing_ref_type_child_of = OPEN_TRACING_REF_TYPE_KEY.string("child_of")
// The parent Span doesn't depend in any way on the result of the child Span
// Stability: development
export let open_tracing_ref_type_follows_from = OPEN_TRACING_REF_TYPE_KEY.string("follows_from")

// Namespace: os
// OSBuildIDKey is the attribute Key conforming to the "os.build_id" semantic
// conventions. It represents the unique identifier for a particular build or
// compilation of the operating system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "TQ3C.230805.001.B2", "20E247", "22621"
export const OS_BUILD_ID_KEY = ("os.build_id" as attribute::Key)
// OSDescriptionKey is the attribute Key conforming to the "os.description"
// semantic conventions. It represents the human readable (not intended to be
// parsed) OS version information, like e.g. reported by `ver` or
// `lsb_release -a` commands.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Microsoft Windows [Version 10.0.18363.778]", "Ubuntu 18.04.1 LTS"
export const OS_DESCRIPTION_KEY = ("os.description" as attribute::Key)
// OSNameKey is the attribute Key conforming to the "os.name" semantic
// conventions. It represents the human readable operating system name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "iOS", "Android", "Ubuntu"
export const OS_NAME_KEY = ("os.name" as attribute::Key)
// OSTypeKey is the attribute Key conforming to the "os.type" semantic
// conventions. It represents the operating system type.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const OS_TYPE_KEY = ("os.type" as attribute::Key)
// OSVersionKey is the attribute Key conforming to the "os.version" semantic
// conventions. It represents the version string of the operating system as
// defined in [Version Attributes].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "14.2.1", "18.04.1"
//
// [Version Attributes]: /docs/resource/README.md#version-attributes
export const OS_VERSION_KEY = ("os.version" as attribute::Key)

// OSBuildID returns an attribute KeyValue conforming to the "os.build_id"
// semantic conventions. It represents the unique identifier for a particular
// build or compilation of the operating system.
export function os_build_id(val: string) -> attribute::KeyValue {
    return OS_BUILD_ID_KEY.string(val)
}

// OSDescription returns an attribute KeyValue conforming to the "os.description"
// semantic conventions. It represents the human readable (not intended to be
// parsed) OS version information, like e.g. reported by `ver` or
// `lsb_release -a` commands.
export function os_description(val: string) -> attribute::KeyValue {
    return OS_DESCRIPTION_KEY.string(val)
}

// OSName returns an attribute KeyValue conforming to the "os.name" semantic
// conventions. It represents the human readable operating system name.
export function os_name(val: string) -> attribute::KeyValue {
    return OS_NAME_KEY.string(val)
}

// OSVersion returns an attribute KeyValue conforming to the "os.version"
// semantic conventions. It represents the version string of the operating system
// as defined in [Version Attributes].
//
// [Version Attributes]: /docs/resource/README.md#version-attributes
export function os_version(val: string) -> attribute::KeyValue {
    return OS_VERSION_KEY.string(val)
}

// Enum values for os.type
// Microsoft Windows
// Stability: development
export let os_type_windows = OS_TYPE_KEY.string("windows")
// Linux
// Stability: development
export let os_type_linux = OS_TYPE_KEY.string("linux")
// Apple Darwin
// Stability: development
export let os_type_darwin = OS_TYPE_KEY.string("darwin")
// FreeBSD
// Stability: development
export let os_type_free_bsd = OS_TYPE_KEY.string("freebsd")
// NetBSD
// Stability: development
export let os_type_net_bsd = OS_TYPE_KEY.string("netbsd")
// OpenBSD
// Stability: development
export let os_type_open_bsd = OS_TYPE_KEY.string("openbsd")
// DragonFly BSD
// Stability: development
export let os_type_dragonfly_bsd = OS_TYPE_KEY.string("dragonflybsd")
// HP-UX (Hewlett Packard Unix)
// Stability: development
export let os_type_hpux = OS_TYPE_KEY.string("hpux")
// AIX (Advanced Interactive eXecutive)
// Stability: development
export let os_type_aix = OS_TYPE_KEY.string("aix")
// SunOS, Oracle Solaris
// Stability: development
export let os_type_solaris = OS_TYPE_KEY.string("solaris")
// IBM z/OS
// Stability: development
export let os_type_zos = OS_TYPE_KEY.string("zos")

// Namespace: otel
// OTelComponentNameKey is the attribute Key conforming to the
// "otel.component.name" semantic conventions. It represents a name uniquely
// identifying the instance of the OpenTelemetry component within its containing
// SDK instance.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "otlp_grpc_span_exporter/0", "custom-name"
// Note: Implementations SHOULD ensure a low cardinality for this attribute,
// even across application or SDK restarts.
// E.g. implementations MUST NOT use UUIDs as values for this attribute.
//
// Implementations MAY achieve these goals by following a
// `<otel.component.type>/<instance-counter>` pattern, e.g.
// `batching_span_processor/0`.
// Hereby `otel.component.type` refers to the corresponding attribute value of
// the component.
//
// The value of `instance-counter` MAY be automatically assigned by the
// component and uniqueness within the enclosing SDK instance MUST be
// guaranteed.
// For example, `<instance-counter>` MAY be implemented by using a monotonically
// increasing counter (starting with `0`), which is incremented every time an
// instance of the given component type is started.
//
// With this implementation, for example the first Batching Span Processor would
// have `batching_span_processor/0`
// as `otel.component.name`, the second one `batching_span_processor/1` and so
// on.
// These values will therefore be reused in the case of an application restart.
export const O_TEL_COMPONENT_NAME_KEY = ("otel.component.name" as attribute::Key)
// OTelComponentTypeKey is the attribute Key conforming to the
// "otel.component.type" semantic conventions. It represents a name identifying
// the type of the OpenTelemetry component.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "batching_span_processor", "com.example.MySpanExporter"
// Note: If none of the standardized values apply, implementations SHOULD use
// the language-defined name of the type.
// E.g. for Java the fully qualified classname SHOULD be used in this case.
export const O_TEL_COMPONENT_TYPE_KEY = ("otel.component.type" as attribute::Key)
// OTelScopeNameKey is the attribute Key conforming to the "otel.scope.name"
// semantic conventions. It represents the name of the instrumentation scope - (
// `InstrumentationScope.Name` in OTLP).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "io.opentelemetry.contrib.mongodb"
export const O_TEL_SCOPE_NAME_KEY = ("otel.scope.name" as attribute::Key)
// OTelScopeSchemaURLKey is the attribute Key conforming to the
// "otel.scope.schema_url" semantic conventions. It represents the schema URL of
// the instrumentation scope.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "https://opentelemetry.io/schemas/1.31.0"
export const O_TEL_SCOPE_SCHEMA_URL_KEY = ("otel.scope.schema_url" as attribute::Key)
// OTelScopeVersionKey is the attribute Key conforming to the
// "otel.scope.version" semantic conventions. It represents the version of the
// instrumentation scope - (`InstrumentationScope.Version` in OTLP).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "1.0.0"
export const O_TEL_SCOPE_VERSION_KEY = ("otel.scope.version" as attribute::Key)
// OTelSpanParentOriginKey is the attribute Key conforming to the
// "otel.span.parent.origin" semantic conventions. It represents the determines
// whether the span has a parent span, and if so,
// [whether it is a remote parent].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [whether it is a remote parent]: https://opentelemetry.io/docs/specs/otel/trace/api/#isremote
export const O_TEL_SPAN_PARENT_ORIGIN_KEY = ("otel.span.parent.origin" as attribute::Key)
// OTelSpanSamplingResultKey is the attribute Key conforming to the
// "otel.span.sampling_result" semantic conventions. It represents the result
// value of the sampler for this span.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const O_TEL_SPAN_SAMPLING_RESULT_KEY = ("otel.span.sampling_result" as attribute::Key)
// OTelStatusCodeKey is the attribute Key conforming to the "otel.status_code"
// semantic conventions. It represents the name of the code, either "OK" or
// "ERROR". MUST NOT be set if the status code is UNSET.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples:
export const O_TEL_STATUS_CODE_KEY = ("otel.status_code" as attribute::Key)
// OTelStatusDescriptionKey is the attribute Key conforming to the
// "otel.status_description" semantic conventions. It represents the description
// of the Status if it has a value, otherwise not set.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "resource not found"
export const O_TEL_STATUS_DESCRIPTION_KEY = ("otel.status_description" as attribute::Key)

// OTelComponentName returns an attribute KeyValue conforming to the
// "otel.component.name" semantic conventions. It represents a name uniquely
// identifying the instance of the OpenTelemetry component within its containing
// SDK instance.
export function o_tel_component_name(val: string) -> attribute::KeyValue {
    return O_TEL_COMPONENT_NAME_KEY.string(val)
}

// OTelScopeName returns an attribute KeyValue conforming to the
// "otel.scope.name" semantic conventions. It represents the name of the
// instrumentation scope - (`InstrumentationScope.Name` in OTLP).
export function o_tel_scope_name(val: string) -> attribute::KeyValue {
    return O_TEL_SCOPE_NAME_KEY.string(val)
}

// OTelScopeSchemaURL returns an attribute KeyValue conforming to the
// "otel.scope.schema_url" semantic conventions. It represents the schema URL of
// the instrumentation scope.
export function o_tel_scope_schema_url(val: string) -> attribute::KeyValue {
    return O_TEL_SCOPE_SCHEMA_URL_KEY.string(val)
}

// OTelScopeVersion returns an attribute KeyValue conforming to the
// "otel.scope.version" semantic conventions. It represents the version of the
// instrumentation scope - (`InstrumentationScope.Version` in OTLP).
export function o_tel_scope_version(val: string) -> attribute::KeyValue {
    return O_TEL_SCOPE_VERSION_KEY.string(val)
}

// OTelStatusDescription returns an attribute KeyValue conforming to the
// "otel.status_description" semantic conventions. It represents the description
// of the Status if it has a value, otherwise not set.
export function o_tel_status_description(val: string) -> attribute::KeyValue {
    return O_TEL_STATUS_DESCRIPTION_KEY.string(val)
}

// Enum values for otel.component.type
// The builtin SDK batching span processor
//
// Stability: development
export let o_tel_component_type_batching_span_processor = O_TEL_COMPONENT_TYPE_KEY.string("batching_span_processor")
// The builtin SDK simple span processor
//
// Stability: development
export let o_tel_component_type_simple_span_processor = O_TEL_COMPONENT_TYPE_KEY.string("simple_span_processor")
// The builtin SDK batching log record processor
//
// Stability: development
export let o_tel_component_type_batching_log_processor = O_TEL_COMPONENT_TYPE_KEY.string("batching_log_processor")
// The builtin SDK simple log record processor
//
// Stability: development
export let o_tel_component_type_simple_log_processor = O_TEL_COMPONENT_TYPE_KEY.string("simple_log_processor")
// OTLP span exporter over gRPC with protobuf serialization
//
// Stability: development
export let o_tel_component_type_otlp_grpc_span_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_grpc_span_exporter")
// OTLP span exporter over HTTP with protobuf serialization
//
// Stability: development
export let o_tel_component_type_otlp_http_span_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_http_span_exporter")
// OTLP span exporter over HTTP with JSON serialization
//
// Stability: development
export let o_tel_component_type_otlp_httpjson_span_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_http_json_span_exporter")
// Zipkin span exporter over HTTP
//
// Stability: development
export let o_tel_component_type_zipkin_http_span_exporter = O_TEL_COMPONENT_TYPE_KEY.string("zipkin_http_span_exporter")
// OTLP log record exporter over gRPC with protobuf serialization
//
// Stability: development
export let o_tel_component_type_otlp_grpc_log_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_grpc_log_exporter")
// OTLP log record exporter over HTTP with protobuf serialization
//
// Stability: development
export let o_tel_component_type_otlp_http_log_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_http_log_exporter")
// OTLP log record exporter over HTTP with JSON serialization
//
// Stability: development
export let o_tel_component_type_otlp_httpjson_log_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_http_json_log_exporter")
// The builtin SDK periodically exporting metric reader
//
// Stability: development
export let o_tel_component_type_periodic_metric_reader = O_TEL_COMPONENT_TYPE_KEY.string("periodic_metric_reader")
// OTLP metric exporter over gRPC with protobuf serialization
//
// Stability: development
export let o_tel_component_type_otlp_grpc_metric_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_grpc_metric_exporter")
// OTLP metric exporter over HTTP with protobuf serialization
//
// Stability: development
export let o_tel_component_type_otlp_http_metric_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_http_metric_exporter")
// OTLP metric exporter over HTTP with JSON serialization
//
// Stability: development
export let o_tel_component_type_otlp_httpjson_metric_exporter = O_TEL_COMPONENT_TYPE_KEY.string("otlp_http_json_metric_exporter")
// Prometheus metric exporter over HTTP with the default text-based format
//
// Stability: development
export let o_tel_component_type_prometheus_http_text_metric_exporter = O_TEL_COMPONENT_TYPE_KEY.string("prometheus_http_text_metric_exporter")

// Enum values for otel.span.parent.origin
// The span does not have a parent, it is a root span
// Stability: development
export let o_tel_span_parent_origin_none = O_TEL_SPAN_PARENT_ORIGIN_KEY.string("none")
// The span has a parent and the parent's span context [isRemote()] is false
// Stability: development
//
// [isRemote()]: https://opentelemetry.io/docs/specs/otel/trace/api/#isremote
export let o_tel_span_parent_origin_local = O_TEL_SPAN_PARENT_ORIGIN_KEY.string("local")
// The span has a parent and the parent's span context [isRemote()] is true
// Stability: development
//
// [isRemote()]: https://opentelemetry.io/docs/specs/otel/trace/api/#isremote
export let o_tel_span_parent_origin_remote = O_TEL_SPAN_PARENT_ORIGIN_KEY.string("remote")

// Enum values for otel.span.sampling_result
// The span is not sampled and not recording
// Stability: development
export let o_tel_span_sampling_result_drop = O_TEL_SPAN_SAMPLING_RESULT_KEY.string("DROP")
// The span is not sampled, but recording
// Stability: development
export let o_tel_span_sampling_result_record_only = O_TEL_SPAN_SAMPLING_RESULT_KEY.string("RECORD_ONLY")
// The span is sampled and recording
// Stability: development
export let o_tel_span_sampling_result_record_and_sample = O_TEL_SPAN_SAMPLING_RESULT_KEY.string("RECORD_AND_SAMPLE")

// Enum values for otel.status_code
// The operation has been validated by an Application developer or Operator to
// have completed successfully.
// Stability: stable
export let o_tel_status_code_ok = O_TEL_STATUS_CODE_KEY.string("OK")
// The operation contains an error.
// Stability: stable
export let o_tel_status_code_error = O_TEL_STATUS_CODE_KEY.string("ERROR")

// Namespace: peer
// PeerServiceKey is the attribute Key conforming to the "peer.service" semantic
// conventions. It represents the [`service.name`] of the remote service. SHOULD
// be equal to the actual `service.name` resource attribute of the remote
// service if any.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: AuthTokenCache
//
// [`service.name`]: /docs/resource/README.md#service
export const PEER_SERVICE_KEY = ("peer.service" as attribute::Key)

// PeerService returns an attribute KeyValue conforming to the "peer.service"
// semantic conventions. It represents the [`service.name`] of the remote
// service. SHOULD be equal to the actual `service.name` resource attribute of
// the remote service if any.
//
// [`service.name`]: /docs/resource/README.md#service
export function peer_service(val: string) -> attribute::KeyValue {
    return PEER_SERVICE_KEY.string(val)
}

// Namespace: process
// ProcessArgsCountKey is the attribute Key conforming to the
// "process.args_count" semantic conventions. It represents the length of the
// process.command_args array.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 4
// Note: This field can be useful for querying or performing bucket analysis on
// how many arguments were provided to start a process. More arguments may be an
// indication of suspicious activity.
export const PROCESS_ARGS_COUNT_KEY = ("process.args_count" as attribute::Key)
// ProcessCommandKey is the attribute Key conforming to the "process.command"
// semantic conventions. It represents the command used to launch the process
// (i.e. the command name). On Linux based systems, can be set to the zeroth
// string in `proc/[pid]/cmdline`. On Windows, can be set to the first parameter
// extracted from `GetCommandLineW`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "cmd/otelcol"
export const PROCESS_COMMAND_KEY = ("process.command" as attribute::Key)
// ProcessCommandArgsKey is the attribute Key conforming to the
// "process.command_args" semantic conventions. It represents the all the
// command arguments (including the command/executable itself) as received by
// the process. On Linux-based systems (and some other Unixoid systems
// supporting procfs), can be set according to the list of null-delimited
// strings extracted from `proc/[pid]/cmdline`. For libc-based executables, this
// would be the full argv vector passed to `main`. SHOULD NOT be collected by
// default unless there is sanitization that excludes sensitive data.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "cmd/otecol", "--config=config.yaml"
export const PROCESS_COMMAND_ARGS_KEY = ("process.command_args" as attribute::Key)
// ProcessCommandLineKey is the attribute Key conforming to the
// "process.command_line" semantic conventions. It represents the full command
// used to launch the process as a single string representing the full command.
// On Windows, can be set to the result of `GetCommandLineW`. Do not set this if
// you have to assemble it just for monitoring; use `process.command_args`
// instead. SHOULD NOT be collected by default unless there is sanitization that
// excludes sensitive data.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "C:\cmd\otecol --config="my directory\config.yaml""
export const PROCESS_COMMAND_LINE_KEY = ("process.command_line" as attribute::Key)
// ProcessContextSwitchTypeKey is the attribute Key conforming to the
// "process.context_switch_type" semantic conventions. It represents the
// specifies whether the context switches for this data point were voluntary or
// involuntary.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const PROCESS_CONTEXT_SWITCH_TYPE_KEY = ("process.context_switch_type" as attribute::Key)
// ProcessCreationTimeKey is the attribute Key conforming to the
// "process.creation.time" semantic conventions. It represents the date and time
// the process was created, in ISO 8601 format.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2023-11-21T09:25:34.853Z"
export const PROCESS_CREATION_TIME_KEY = ("process.creation.time" as attribute::Key)
// ProcessExecutableBuildIDGNUKey is the attribute Key conforming to the
// "process.executable.build_id.gnu" semantic conventions. It represents the GNU
// build ID as found in the `.note.gnu.build-id` ELF section (hex string).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "c89b11207f6479603b0d49bf291c092c2b719293"
export const PROCESS_EXECUTABLE_BUILD_IDGNU_KEY = ("process.executable.build_id.gnu" as attribute::Key)
// ProcessExecutableBuildIDGoKey is the attribute Key conforming to the
// "process.executable.build_id.go" semantic conventions. It represents the Go
// build ID as retrieved by `go tool buildid <go executable>`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "foh3mEXu7BLZjsN9pOwG/kATcXlYVCDEFouRMQed_/WwRFB1hPo9LBkekthSPG/x8hMC8emW2cCjXD0_1aY"
export const PROCESS_EXECUTABLE_BUILD_ID_GO_KEY = ("process.executable.build_id.go" as attribute::Key)
// ProcessExecutableBuildIDHtlhashKey is the attribute Key conforming to the
// "process.executable.build_id.htlhash" semantic conventions. It represents the
// profiling specific build ID for executables. See the OTel specification for
// Profiles for more information.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "600DCAFE4A110000F2BF38C493F5FB92"
export const PROCESS_EXECUTABLE_BUILD_ID_HTLHASH_KEY = ("process.executable.build_id.htlhash" as attribute::Key)
// ProcessExecutableNameKey is the attribute Key conforming to the
// "process.executable.name" semantic conventions. It represents the name of the
// process executable. On Linux based systems, this SHOULD be set to the base
// name of the target of `/proc/[pid]/exe`. On Windows, this SHOULD be set to
// the base name of `GetProcessImageFileNameW`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "otelcol"
export const PROCESS_EXECUTABLE_NAME_KEY = ("process.executable.name" as attribute::Key)
// ProcessExecutablePathKey is the attribute Key conforming to the
// "process.executable.path" semantic conventions. It represents the full path
// to the process executable. On Linux based systems, can be set to the target
// of `proc/[pid]/exe`. On Windows, can be set to the result of
// `GetProcessImageFileNameW`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/usr/bin/cmd/otelcol"
export const PROCESS_EXECUTABLE_PATH_KEY = ("process.executable.path" as attribute::Key)
// ProcessExitCodeKey is the attribute Key conforming to the "process.exit.code"
// semantic conventions. It represents the exit code of the process.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 127
export const PROCESS_EXIT_CODE_KEY = ("process.exit.code" as attribute::Key)
// ProcessExitTimeKey is the attribute Key conforming to the "process.exit.time"
// semantic conventions. It represents the date and time the process exited, in
// ISO 8601 format.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2023-11-21T09:26:12.315Z"
export const PROCESS_EXIT_TIME_KEY = ("process.exit.time" as attribute::Key)
// ProcessGroupLeaderPIDKey is the attribute Key conforming to the
// "process.group_leader.pid" semantic conventions. It represents the PID of the
// process's group leader. This is also the process group ID (PGID) of the
// process.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 23
export const PROCESS_GROUP_LEADER_PID_KEY = ("process.group_leader.pid" as attribute::Key)
// ProcessInteractiveKey is the attribute Key conforming to the
// "process.interactive" semantic conventions. It represents the whether the
// process is connected to an interactive shell.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const PROCESS_INTERACTIVE_KEY = ("process.interactive" as attribute::Key)
// ProcessLinuxCgroupKey is the attribute Key conforming to the
// "process.linux.cgroup" semantic conventions. It represents the control group
// associated with the process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1:name=systemd:/user.slice/user-1000.slice/session-3.scope",
// "0::/user.slice/user-1000.slice/user@1000.service/tmux-spawn-0267755b-4639-4a27-90ed-f19f88e53748.scope"
// Note: Control groups (cgroups) are a kernel feature used to organize and
// manage process resources. This attribute provides the path(s) to the
// cgroup(s) associated with the process, which should match the contents of the
// [/proc/[PID]/cgroup] file.
//
// [/proc/[PID]/cgroup]: https://man7.org/linux/man-pages/man7/cgroups.7.html
export const PROCESS_LINUX_CGROUP_KEY = ("process.linux.cgroup" as attribute::Key)
// ProcessOwnerKey is the attribute Key conforming to the "process.owner"
// semantic conventions. It represents the username of the user that owns the
// process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "root"
export const PROCESS_OWNER_KEY = ("process.owner" as attribute::Key)
// ProcessPagingFaultTypeKey is the attribute Key conforming to the
// "process.paging.fault_type" semantic conventions. It represents the type of
// page fault for this data point. Type `major` is for major/hard page faults,
// and `minor` is for minor/soft page faults.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const PROCESS_PAGING_FAULT_TYPE_KEY = ("process.paging.fault_type" as attribute::Key)
// ProcessParentPIDKey is the attribute Key conforming to the
// "process.parent_pid" semantic conventions. It represents the parent Process
// identifier (PPID).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 111
export const PROCESS_PARENT_PID_KEY = ("process.parent_pid" as attribute::Key)
// ProcessPIDKey is the attribute Key conforming to the "process.pid" semantic
// conventions. It represents the process identifier (PID).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1234
export const PROCESS_PID_KEY = ("process.pid" as attribute::Key)
// ProcessRealUserIDKey is the attribute Key conforming to the
// "process.real_user.id" semantic conventions. It represents the real user ID
// (RUID) of the process.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1000
export const PROCESS_REAL_USER_ID_KEY = ("process.real_user.id" as attribute::Key)
// ProcessRealUserNameKey is the attribute Key conforming to the
// "process.real_user.name" semantic conventions. It represents the username of
// the real user of the process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "operator"
export const PROCESS_REAL_USER_NAME_KEY = ("process.real_user.name" as attribute::Key)
// ProcessRuntimeDescriptionKey is the attribute Key conforming to the
// "process.runtime.description" semantic conventions. It represents an
// additional description about the runtime of the process, for example a
// specific vendor customization of the runtime environment.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: Eclipse OpenJ9 Eclipse OpenJ9 VM openj9-0.21.0
export const PROCESS_RUNTIME_DESCRIPTION_KEY = ("process.runtime.description" as attribute::Key)
// ProcessRuntimeNameKey is the attribute Key conforming to the
// "process.runtime.name" semantic conventions. It represents the name of the
// runtime of this process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "OpenJDK Runtime Environment"
export const PROCESS_RUNTIME_NAME_KEY = ("process.runtime.name" as attribute::Key)
// ProcessRuntimeVersionKey is the attribute Key conforming to the
// "process.runtime.version" semantic conventions. It represents the version of
// the runtime of this process, as returned by the runtime without modification.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 14.0.2
export const PROCESS_RUNTIME_VERSION_KEY = ("process.runtime.version" as attribute::Key)
// ProcessSavedUserIDKey is the attribute Key conforming to the
// "process.saved_user.id" semantic conventions. It represents the saved user ID
// (SUID) of the process.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1002
export const PROCESS_SAVED_USER_ID_KEY = ("process.saved_user.id" as attribute::Key)
// ProcessSavedUserNameKey is the attribute Key conforming to the
// "process.saved_user.name" semantic conventions. It represents the username of
// the saved user.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "operator"
export const PROCESS_SAVED_USER_NAME_KEY = ("process.saved_user.name" as attribute::Key)
// ProcessSessionLeaderPIDKey is the attribute Key conforming to the
// "process.session_leader.pid" semantic conventions. It represents the PID of
// the process's session leader. This is also the session ID (SID) of the
// process.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 14
export const PROCESS_SESSION_LEADER_PID_KEY = ("process.session_leader.pid" as attribute::Key)
// ProcessTitleKey is the attribute Key conforming to the "process.title"
// semantic conventions. It represents the process title (proctitle).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "cat /etc/hostname", "xfce4-session", "bash"
// Note: In many Unix-like systems, process title (proctitle), is the string
// that represents the name or command line of a running process, displayed by
// system monitoring tools like ps, top, and htop.
export const PROCESS_TITLE_KEY = ("process.title" as attribute::Key)
// ProcessUserIDKey is the attribute Key conforming to the "process.user.id"
// semantic conventions. It represents the effective user ID (EUID) of the
// process.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1001
export const PROCESS_USER_ID_KEY = ("process.user.id" as attribute::Key)
// ProcessUserNameKey is the attribute Key conforming to the "process.user.name"
// semantic conventions. It represents the username of the effective user of the
// process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "root"
export const PROCESS_USER_NAME_KEY = ("process.user.name" as attribute::Key)
// ProcessVpidKey is the attribute Key conforming to the "process.vpid" semantic
// conventions. It represents the virtual process identifier.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 12
// Note: The process ID within a PID namespace. This is not necessarily unique
// across all processes on the host but it is unique within the process
// namespace that the process exists within.
export const PROCESS_VPID_KEY = ("process.vpid" as attribute::Key)
// ProcessWorkingDirectoryKey is the attribute Key conforming to the
// "process.working_directory" semantic conventions. It represents the working
// directory of the process.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/root"
export const PROCESS_WORKING_DIRECTORY_KEY = ("process.working_directory" as attribute::Key)

// ProcessArgsCount returns an attribute KeyValue conforming to the
// "process.args_count" semantic conventions. It represents the length of the
// process.command_args array.
export function process_args_count(val: integer) -> attribute::KeyValue {
    return PROCESS_ARGS_COUNT_KEY.int(val)
}

// ProcessCommand returns an attribute KeyValue conforming to the
// "process.command" semantic conventions. It represents the command used to
// launch the process (i.e. the command name). On Linux based systems, can be set
// to the zeroth string in `proc/[pid]/cmdline`. On Windows, can be set to the
// first parameter extracted from `GetCommandLineW`.
export function process_command(val: string) -> attribute::KeyValue {
    return PROCESS_COMMAND_KEY.string(val)
}

// ProcessCommandArgs returns an attribute KeyValue conforming to the
// "process.command_args" semantic conventions. It represents the all the command
// arguments (including the command/executable itself) as received by the
// process. On Linux-based systems (and some other Unixoid systems supporting
// procfs), can be set according to the list of null-delimited strings extracted
// from `proc/[pid]/cmdline`. For libc-based executables, this would be the full
// argv vector passed to `main`. SHOULD NOT be collected by default unless there
// is sanitization that excludes sensitive data.
export function process_command_args(val: [string]...) -> attribute::KeyValue {
    return PROCESS_COMMAND_ARGS_KEY.string_slice(val)
}

// ProcessCommandLine returns an attribute KeyValue conforming to the
// "process.command_line" semantic conventions. It represents the full command
// used to launch the process as a single string representing the full command.
// On Windows, can be set to the result of `GetCommandLineW`. Do not set this if
// you have to assemble it just for monitoring; use `process.command_args`
// instead. SHOULD NOT be collected by default unless there is sanitization that
// excludes sensitive data.
export function process_command_line(val: string) -> attribute::KeyValue {
    return PROCESS_COMMAND_LINE_KEY.string(val)
}

// ProcessCreationTime returns an attribute KeyValue conforming to the
// "process.creation.time" semantic conventions. It represents the date and time
// the process was created, in ISO 8601 format.
export function process_creation_time(val: string) -> attribute::KeyValue {
    return PROCESS_CREATION_TIME_KEY.string(val)
}

// ProcessEnvironmentVariable returns an attribute KeyValue conforming to the
// "process.environment_variable" semantic conventions. It represents the process
// environment variables, `<key>` being the environment variable name, the value
// being the environment variable value.
export function process_environment_variable(key: string, val: string) -> attribute::KeyValue {
    return attribute::string_val("process.environment_variable." + key, val)
}

// ProcessExecutableBuildIDGNU returns an attribute KeyValue conforming to the
// "process.executable.build_id.gnu" semantic conventions. It represents the GNU
// build ID as found in the `.note.gnu.build-id` ELF section (hex string).
export function process_executable_build_idgnu(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_BUILD_IDGNU_KEY.string(val)
}

// ProcessExecutableBuildIDGo returns an attribute KeyValue conforming to the
// "process.executable.build_id.go" semantic conventions. It represents the Go
// build ID as retrieved by `go tool buildid <go executable>`.
export function process_executable_build_id_go(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_BUILD_ID_GO_KEY.string(val)
}

// ProcessExecutableBuildIDHtlhash returns an attribute KeyValue conforming to
// the "process.executable.build_id.htlhash" semantic conventions. It represents
// the profiling specific build ID for executables. See the OTel specification
// for Profiles for more information.
export function process_executable_build_id_htlhash(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_BUILD_ID_HTLHASH_KEY.string(val)
}

// ProcessExecutableName returns an attribute KeyValue conforming to the
// "process.executable.name" semantic conventions. It represents the name of the
// process executable. On Linux based systems, this SHOULD be set to the base
// name of the target of `/proc/[pid]/exe`. On Windows, this SHOULD be set to the
// base name of `GetProcessImageFileNameW`.
export function process_executable_name(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_NAME_KEY.string(val)
}

// ProcessExecutablePath returns an attribute KeyValue conforming to the
// "process.executable.path" semantic conventions. It represents the full path to
// the process executable. On Linux based systems, can be set to the target of
// `proc/[pid]/exe`. On Windows, can be set to the result of
// `GetProcessImageFileNameW`.
export function process_executable_path(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_PATH_KEY.string(val)
}

// ProcessExitCode returns an attribute KeyValue conforming to the
// "process.exit.code" semantic conventions. It represents the exit code of the
// process.
export function process_exit_code(val: integer) -> attribute::KeyValue {
    return PROCESS_EXIT_CODE_KEY.int(val)
}

// ProcessExitTime returns an attribute KeyValue conforming to the
// "process.exit.time" semantic conventions. It represents the date and time the
// process exited, in ISO 8601 format.
export function process_exit_time(val: string) -> attribute::KeyValue {
    return PROCESS_EXIT_TIME_KEY.string(val)
}

// ProcessGroupLeaderPID returns an attribute KeyValue conforming to the
// "process.group_leader.pid" semantic conventions. It represents the PID of the
// process's group leader. This is also the process group ID (PGID) of the
// process.
export function process_group_leader_pid(val: integer) -> attribute::KeyValue {
    return PROCESS_GROUP_LEADER_PID_KEY.int(val)
}

// ProcessInteractive returns an attribute KeyValue conforming to the
// "process.interactive" semantic conventions. It represents the whether the
// process is connected to an interactive shell.
export function process_interactive(val: boolean) -> attribute::KeyValue {
    return PROCESS_INTERACTIVE_KEY.bool(val)
}

// ProcessLinuxCgroup returns an attribute KeyValue conforming to the
// "process.linux.cgroup" semantic conventions. It represents the control group
// associated with the process.
export function process_linux_cgroup(val: string) -> attribute::KeyValue {
    return PROCESS_LINUX_CGROUP_KEY.string(val)
}

// ProcessOwner returns an attribute KeyValue conforming to the "process.owner"
// semantic conventions. It represents the username of the user that owns the
// process.
export function process_owner(val: string) -> attribute::KeyValue {
    return PROCESS_OWNER_KEY.string(val)
}

// ProcessParentPID returns an attribute KeyValue conforming to the
// "process.parent_pid" semantic conventions. It represents the parent Process
// identifier (PPID).
export function process_parent_pid(val: integer) -> attribute::KeyValue {
    return PROCESS_PARENT_PID_KEY.int(val)
}

// ProcessPID returns an attribute KeyValue conforming to the "process.pid"
// semantic conventions. It represents the process identifier (PID).
export function process_pid(val: integer) -> attribute::KeyValue {
    return PROCESS_PID_KEY.int(val)
}

// ProcessRealUserID returns an attribute KeyValue conforming to the
// "process.real_user.id" semantic conventions. It represents the real user ID
// (RUID) of the process.
export function process_real_user_id(val: integer) -> attribute::KeyValue {
    return PROCESS_REAL_USER_ID_KEY.int(val)
}

// ProcessRealUserName returns an attribute KeyValue conforming to the
// "process.real_user.name" semantic conventions. It represents the username of
// the real user of the process.
export function process_real_user_name(val: string) -> attribute::KeyValue {
    return PROCESS_REAL_USER_NAME_KEY.string(val)
}

// ProcessRuntimeDescription returns an attribute KeyValue conforming to the
// "process.runtime.description" semantic conventions. It represents an
// additional description about the runtime of the process, for example a
// specific vendor customization of the runtime environment.
export function process_runtime_description(val: string) -> attribute::KeyValue {
    return PROCESS_RUNTIME_DESCRIPTION_KEY.string(val)
}

// ProcessRuntimeName returns an attribute KeyValue conforming to the
// "process.runtime.name" semantic conventions. It represents the name of the
// runtime of this process.
export function process_runtime_name(val: string) -> attribute::KeyValue {
    return PROCESS_RUNTIME_NAME_KEY.string(val)
}

// ProcessRuntimeVersion returns an attribute KeyValue conforming to the
// "process.runtime.version" semantic conventions. It represents the version of
// the runtime of this process, as returned by the runtime without modification.
export function process_runtime_version(val: string) -> attribute::KeyValue {
    return PROCESS_RUNTIME_VERSION_KEY.string(val)
}

// ProcessSavedUserID returns an attribute KeyValue conforming to the
// "process.saved_user.id" semantic conventions. It represents the saved user ID
// (SUID) of the process.
export function process_saved_user_id(val: integer) -> attribute::KeyValue {
    return PROCESS_SAVED_USER_ID_KEY.int(val)
}

// ProcessSavedUserName returns an attribute KeyValue conforming to the
// "process.saved_user.name" semantic conventions. It represents the username of
// the saved user.
export function process_saved_user_name(val: string) -> attribute::KeyValue {
    return PROCESS_SAVED_USER_NAME_KEY.string(val)
}

// ProcessSessionLeaderPID returns an attribute KeyValue conforming to the
// "process.session_leader.pid" semantic conventions. It represents the PID of
// the process's session leader. This is also the session ID (SID) of the
// process.
export function process_session_leader_pid(val: integer) -> attribute::KeyValue {
    return PROCESS_SESSION_LEADER_PID_KEY.int(val)
}

// ProcessTitle returns an attribute KeyValue conforming to the "process.title"
// semantic conventions. It represents the process title (proctitle).
export function process_title(val: string) -> attribute::KeyValue {
    return PROCESS_TITLE_KEY.string(val)
}

// ProcessUserID returns an attribute KeyValue conforming to the
// "process.user.id" semantic conventions. It represents the effective user ID
// (EUID) of the process.
export function process_user_id(val: integer) -> attribute::KeyValue {
    return PROCESS_USER_ID_KEY.int(val)
}

// ProcessUserName returns an attribute KeyValue conforming to the
// "process.user.name" semantic conventions. It represents the username of the
// effective user of the process.
export function process_user_name(val: string) -> attribute::KeyValue {
    return PROCESS_USER_NAME_KEY.string(val)
}

// ProcessVpid returns an attribute KeyValue conforming to the "process.vpid"
// semantic conventions. It represents the virtual process identifier.
export function process_vpid(val: integer) -> attribute::KeyValue {
    return PROCESS_VPID_KEY.int(val)
}

// ProcessWorkingDirectory returns an attribute KeyValue conforming to the
// "process.working_directory" semantic conventions. It represents the working
// directory of the process.
export function process_working_directory(val: string) -> attribute::KeyValue {
    return PROCESS_WORKING_DIRECTORY_KEY.string(val)
}

// Enum values for process.context_switch_type
// voluntary
// Stability: development
export let process_context_switch_type_voluntary = PROCESS_CONTEXT_SWITCH_TYPE_KEY.string("voluntary")
// involuntary
// Stability: development
export let process_context_switch_type_involuntary = PROCESS_CONTEXT_SWITCH_TYPE_KEY.string("involuntary")

// Enum values for process.paging.fault_type
// major
// Stability: development
export let process_paging_fault_type_major = PROCESS_PAGING_FAULT_TYPE_KEY.string("major")
// minor
// Stability: development
export let process_paging_fault_type_minor = PROCESS_PAGING_FAULT_TYPE_KEY.string("minor")

// Namespace: profile
// ProfileFrameTypeKey is the attribute Key conforming to the
// "profile.frame.type" semantic conventions. It represents the describes the
// interpreter or compiler of a single frame.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "cpython"
export const PROFILE_FRAME_TYPE_KEY = ("profile.frame.type" as attribute::Key)

// Enum values for profile.frame.type
// [.NET]
//
// Stability: development
//
// [.NET]: https://wikipedia.org/wiki/.NET
export let profile_frame_type_dotnet = PROFILE_FRAME_TYPE_KEY.string("dotnet")
// [JVM]
//
// Stability: development
//
// [JVM]: https://wikipedia.org/wiki/Java_virtual_machine
export let profile_frame_type_jvm = PROFILE_FRAME_TYPE_KEY.string("jvm")
// [Kernel]
//
// Stability: development
//
// [Kernel]: https://wikipedia.org/wiki/Kernel_(operating_system)
export let profile_frame_type_kernel = PROFILE_FRAME_TYPE_KEY.string("kernel")
// Can be one of but not limited to [C], [C++], [Go] or [Rust]. If possible, a
// more precise value MUST be used.
//
// Stability: development
//
// [C]: https://wikipedia.org/wiki/C_(programming_language)
// [C++]: https://wikipedia.org/wiki/C%2B%2B
// [Go]: https://wikipedia.org/wiki/Go_(programming_language)
// [Rust]: https://wikipedia.org/wiki/Rust_(programming_language)
export let profile_frame_type_native = PROFILE_FRAME_TYPE_KEY.string("native")
// [Perl]
//
// Stability: development
//
// [Perl]: https://wikipedia.org/wiki/Perl
export let profile_frame_type_perl = PROFILE_FRAME_TYPE_KEY.string("perl")
// [PHP]
//
// Stability: development
//
// [PHP]: https://wikipedia.org/wiki/PHP
export let profile_frame_type_php = PROFILE_FRAME_TYPE_KEY.string("php")
// [Python]
//
// Stability: development
//
// [Python]: https://wikipedia.org/wiki/Python_(programming_language)
export let profile_frame_type_cpython = PROFILE_FRAME_TYPE_KEY.string("cpython")
// [Ruby]
//
// Stability: development
//
// [Ruby]: https://wikipedia.org/wiki/Ruby_(programming_language)
export let profile_frame_type_ruby = PROFILE_FRAME_TYPE_KEY.string("ruby")
// [V8JS]
//
// Stability: development
//
// [V8JS]: https://wikipedia.org/wiki/V8_(JavaScript_engine)
export let profile_frame_type_v8_js = PROFILE_FRAME_TYPE_KEY.string("v8js")
// [Erlang]
//
// Stability: development
//
// [Erlang]: https://en.wikipedia.org/wiki/BEAM_(Erlang_virtual_machine)
export let profile_frame_type_beam = PROFILE_FRAME_TYPE_KEY.string("beam")
// [Go],
//
// Stability: development
//
// [Go]: https://wikipedia.org/wiki/Go_(programming_language)
export let profile_frame_type_go = PROFILE_FRAME_TYPE_KEY.string("go")
// [Rust]
//
// Stability: development
//
// [Rust]: https://wikipedia.org/wiki/Rust_(programming_language)
export let profile_frame_type_rust = PROFILE_FRAME_TYPE_KEY.string("rust")

// Namespace: rpc
// RPCConnectRPCErrorCodeKey is the attribute Key conforming to the
// "rpc.connect_rpc.error_code" semantic conventions. It represents the
// [error codes] of the Connect request. Error codes are always string values.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [error codes]: https://connectrpc.com//docs/protocol/#error-codes
export const RPC_CONNECT_RPC_ERROR_CODE_KEY = ("rpc.connect_rpc.error_code" as attribute::Key)
// RPCGRPCStatusCodeKey is the attribute Key conforming to the
// "rpc.grpc.status_code" semantic conventions. It represents the
// [numeric status code] of the gRPC request.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [numeric status code]: https://github.com/grpc/grpc/blob/v1.33.2/doc/statuscodes.md
export const RPCGRPC_STATUS_CODE_KEY = ("rpc.grpc.status_code" as attribute::Key)
// RPCJSONRPCErrorCodeKey is the attribute Key conforming to the
// "rpc.jsonrpc.error_code" semantic conventions. It represents the `error.code`
//  property of response if it is an error response.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: -32700, 100
export const RPCJSONRPC_ERROR_CODE_KEY = ("rpc.jsonrpc.error_code" as attribute::Key)
// RPCJSONRPCErrorMessageKey is the attribute Key conforming to the
// "rpc.jsonrpc.error_message" semantic conventions. It represents the
// `error.message` property of response if it is an error response.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Parse error", "User already exists"
export const RPCJSONRPC_ERROR_MESSAGE_KEY = ("rpc.jsonrpc.error_message" as attribute::Key)
// RPCJSONRPCRequestIDKey is the attribute Key conforming to the
// "rpc.jsonrpc.request_id" semantic conventions. It represents the `id`
// property of request or response. Since protocol allows id to be int, string,
// `null` or missing (for notifications), value is expected to be cast to string
// for simplicity. Use empty string in case of `null` value. Omit entirely if
// this is a notification.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "10", "request-7", ""
export const RPCJSONRPC_REQUEST_ID_KEY = ("rpc.jsonrpc.request_id" as attribute::Key)
// RPCJSONRPCVersionKey is the attribute Key conforming to the
// "rpc.jsonrpc.version" semantic conventions. It represents the protocol
// version as in `jsonrpc` property of request/response. Since JSON-RPC 1.0
// doesn't specify this, the value can be omitted.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2.0", "1.0"
export const RPCJSONRPC_VERSION_KEY = ("rpc.jsonrpc.version" as attribute::Key)
// RPCMessageCompressedSizeKey is the attribute Key conforming to the
// "rpc.message.compressed_size" semantic conventions. It represents the
// compressed size of the message in bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const RPC_MESSAGE_COMPRESSED_SIZE_KEY = ("rpc.message.compressed_size" as attribute::Key)
// RPCMessageIDKey is the attribute Key conforming to the "rpc.message.id"
// semantic conventions. It MUST be calculated as two different counters
// starting from `1` one for sent messages and one for received message..
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: This way we guarantee that the values will be consistent between
// different implementations.
export const RPC_MESSAGE_ID_KEY = ("rpc.message.id" as attribute::Key)
// RPCMessageTypeKey is the attribute Key conforming to the "rpc.message.type"
// semantic conventions. It represents the whether this is a received or sent
// message.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const RPC_MESSAGE_TYPE_KEY = ("rpc.message.type" as attribute::Key)
// RPCMessageUncompressedSizeKey is the attribute Key conforming to the
// "rpc.message.uncompressed_size" semantic conventions. It represents the
// uncompressed size of the message in bytes.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const RPC_MESSAGE_UNCOMPRESSED_SIZE_KEY = ("rpc.message.uncompressed_size" as attribute::Key)
// RPCMethodKey is the attribute Key conforming to the "rpc.method" semantic
// conventions. It represents the name of the (logical) method being called,
// must be equal to the $method part in the span name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: exampleMethod
// Note: This is the logical name of the method from the RPC interface
// perspective, which can be different from the name of any implementing
// method/function. The `code.function.name` attribute may be used to store the
// latter (e.g., method actually executing the call on the server side, RPC
// client stub method on the client side).
export const RPC_METHOD_KEY = ("rpc.method" as attribute::Key)
// RPCServiceKey is the attribute Key conforming to the "rpc.service" semantic
// conventions. It represents the full (logical) name of the service being
// called, including its package name, if applicable.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: myservice.EchoService
// Note: This is the logical name of the service from the RPC interface
// perspective, which can be different from the name of any implementing class.
// The `code.namespace` attribute may be used to store the latter (despite the
// attribute name, it may include a class name; e.g., class with method actually
// executing the call on the server side, RPC client stub class on the client
// side).
export const RPC_SERVICE_KEY = ("rpc.service" as attribute::Key)
// RPCSystemKey is the attribute Key conforming to the "rpc.system" semantic
// conventions. It represents a string identifying the remoting system. See
// below for a list of well-known identifiers.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
export const RPC_SYSTEM_KEY = ("rpc.system" as attribute::Key)

// RPCConnectRPCRequestMetadata returns an attribute KeyValue conforming to the
// "rpc.connect_rpc.request.metadata" semantic conventions. It represents the
// connect request metadata, `<key>` being the normalized Connect Metadata key
// (lowercase), the value being the metadata values.
export function rpc_connect_rpc_request_metadata(key: string, val: [string]...) -> attribute::KeyValue {
    return attribute::string_slice("rpc.connect_rpc.request.metadata." + key, val)
}

// RPCConnectRPCResponseMetadata returns an attribute KeyValue conforming to the
// "rpc.connect_rpc.response.metadata" semantic conventions. It represents the
// connect response metadata, `<key>` being the normalized Connect Metadata key
// (lowercase), the value being the metadata values.
export function rpc_connect_rpc_response_metadata(key: string, val: [string]...) -> attribute::KeyValue {
    return attribute::string_slice("rpc.connect_rpc.response.metadata." + key, val)
}

// RPCGRPCRequestMetadata returns an attribute KeyValue conforming to the
// "rpc.grpc.request.metadata" semantic conventions. It represents the gRPC
// request metadata, `<key>` being the normalized gRPC Metadata key (lowercase),
// the value being the metadata values.
export function rpcgrpc_request_metadata(key: string, val: [string]...) -> attribute::KeyValue {
    return attribute::string_slice("rpc.grpc.request.metadata." + key, val)
}

// RPCGRPCResponseMetadata returns an attribute KeyValue conforming to the
// "rpc.grpc.response.metadata" semantic conventions. It represents the gRPC
// response metadata, `<key>` being the normalized gRPC Metadata key (lowercase),
// the value being the metadata values.
export function rpcgrpc_response_metadata(key: string, val: [string]...) -> attribute::KeyValue {
    return attribute::string_slice("rpc.grpc.response.metadata." + key, val)
}

// RPCJSONRPCErrorCode returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.error_code" semantic conventions. It represents the `error.code`
// property of response if it is an error response.
export function rpcjsonrpc_error_code(val: integer) -> attribute::KeyValue {
    return RPCJSONRPC_ERROR_CODE_KEY.int(val)
}

// RPCJSONRPCErrorMessage returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.error_message" semantic conventions. It represents the
// `error.message` property of response if it is an error response.
export function rpcjsonrpc_error_message(val: string) -> attribute::KeyValue {
    return RPCJSONRPC_ERROR_MESSAGE_KEY.string(val)
}

// RPCJSONRPCRequestID returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.request_id" semantic conventions. It represents the `id` property
// of request or response. Since protocol allows id to be int, string, `null` or
// missing (for notifications), value is expected to be cast to string for
// simplicity. Use empty string in case of `null` value. Omit entirely if this is
// a notification.
export function rpcjsonrpc_request_id(val: string) -> attribute::KeyValue {
    return RPCJSONRPC_REQUEST_ID_KEY.string(val)
}

// RPCJSONRPCVersion returns an attribute KeyValue conforming to the
// "rpc.jsonrpc.version" semantic conventions. It represents the protocol version
// as in `jsonrpc` property of request/response. Since JSON-RPC 1.0 doesn't
// specify this, the value can be omitted.
export function rpcjsonrpc_version(val: string) -> attribute::KeyValue {
    return RPCJSONRPC_VERSION_KEY.string(val)
}

// RPCMessageCompressedSize returns an attribute KeyValue conforming to the
// "rpc.message.compressed_size" semantic conventions. It represents the
// compressed size of the message in bytes.
export function rpc_message_compressed_size(val: integer) -> attribute::KeyValue {
    return RPC_MESSAGE_COMPRESSED_SIZE_KEY.int(val)
}

// RPCMessageID returns an attribute KeyValue conforming to the "rpc.message.id"
// semantic conventions. It MUST be calculated as two different counters starting
// from `1` one for sent messages and one for received message..
export function rpc_message_id(val: integer) -> attribute::KeyValue {
    return RPC_MESSAGE_ID_KEY.int(val)
}

// RPCMessageUncompressedSize returns an attribute KeyValue conforming to the
// "rpc.message.uncompressed_size" semantic conventions. It represents the
// uncompressed size of the message in bytes.
export function rpc_message_uncompressed_size(val: integer) -> attribute::KeyValue {
    return RPC_MESSAGE_UNCOMPRESSED_SIZE_KEY.int(val)
}

// RPCMethod returns an attribute KeyValue conforming to the "rpc.method"
// semantic conventions. It represents the name of the (logical) method being
// called, must be equal to the $method part in the span name.
export function rpc_method(val: string) -> attribute::KeyValue {
    return RPC_METHOD_KEY.string(val)
}

// RPCService returns an attribute KeyValue conforming to the "rpc.service"
// semantic conventions. It represents the full (logical) name of the service
// being called, including its package name, if applicable.
export function rpc_service(val: string) -> attribute::KeyValue {
    return RPC_SERVICE_KEY.string(val)
}

// Enum values for rpc.connect_rpc.error_code
// cancelled
// Stability: development
export let rpc_connect_rpc_error_code_cancelled = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("cancelled")
// unknown
// Stability: development
export let rpc_connect_rpc_error_code_unknown = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("unknown")
// invalid_argument
// Stability: development
export let rpc_connect_rpc_error_code_invalid_argument = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("invalid_argument")
// deadline_exceeded
// Stability: development
export let rpc_connect_rpc_error_code_deadline_exceeded = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("deadline_exceeded")
// not_found
// Stability: development
export let rpc_connect_rpc_error_code_not_found = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("not_found")
// already_exists
// Stability: development
export let rpc_connect_rpc_error_code_already_exists = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("already_exists")
// permission_denied
// Stability: development
export let rpc_connect_rpc_error_code_permission_denied = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("permission_denied")
// resource_exhausted
// Stability: development
export let rpc_connect_rpc_error_code_resource_exhausted = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("resource_exhausted")
// failed_precondition
// Stability: development
export let rpc_connect_rpc_error_code_failed_precondition = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("failed_precondition")
// aborted
// Stability: development
export let rpc_connect_rpc_error_code_aborted = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("aborted")
// out_of_range
// Stability: development
export let rpc_connect_rpc_error_code_out_of_range = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("out_of_range")
// unimplemented
// Stability: development
export let rpc_connect_rpc_error_code_unimplemented = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("unimplemented")
// internal
// Stability: development
export let rpc_connect_rpc_error_code_internal = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("internal")
// unavailable
// Stability: development
export let rpc_connect_rpc_error_code_unavailable = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("unavailable")
// data_loss
// Stability: development
export let rpc_connect_rpc_error_code_data_loss = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("data_loss")
// unauthenticated
// Stability: development
export let rpc_connect_rpc_error_code_unauthenticated = RPC_CONNECT_RPC_ERROR_CODE_KEY.string("unauthenticated")

// Enum values for rpc.grpc.status_code
// OK
// Stability: development
export let rpcgrpc_status_code_ok = RPCGRPC_STATUS_CODE_KEY.int(0)
// CANCELLED
// Stability: development
export let rpcgrpc_status_code_cancelled = RPCGRPC_STATUS_CODE_KEY.int(1)
// UNKNOWN
// Stability: development
export let rpcgrpc_status_code_unknown = RPCGRPC_STATUS_CODE_KEY.int(2)
// INVALID_ARGUMENT
// Stability: development
export let rpcgrpc_status_code_invalid_argument = RPCGRPC_STATUS_CODE_KEY.int(3)
// DEADLINE_EXCEEDED
// Stability: development
export let rpcgrpc_status_code_deadline_exceeded = RPCGRPC_STATUS_CODE_KEY.int(4)
// NOT_FOUND
// Stability: development
export let rpcgrpc_status_code_not_found = RPCGRPC_STATUS_CODE_KEY.int(5)
// ALREADY_EXISTS
// Stability: development
export let rpcgrpc_status_code_already_exists = RPCGRPC_STATUS_CODE_KEY.int(6)
// PERMISSION_DENIED
// Stability: development
export let rpcgrpc_status_code_permission_denied = RPCGRPC_STATUS_CODE_KEY.int(7)
// RESOURCE_EXHAUSTED
// Stability: development
export let rpcgrpc_status_code_resource_exhausted = RPCGRPC_STATUS_CODE_KEY.int(8)
// FAILED_PRECONDITION
// Stability: development
export let rpcgrpc_status_code_failed_precondition = RPCGRPC_STATUS_CODE_KEY.int(9)
// ABORTED
// Stability: development
export let rpcgrpc_status_code_aborted = RPCGRPC_STATUS_CODE_KEY.int(10)
// OUT_OF_RANGE
// Stability: development
export let rpcgrpc_status_code_out_of_range = RPCGRPC_STATUS_CODE_KEY.int(11)
// UNIMPLEMENTED
// Stability: development
export let rpcgrpc_status_code_unimplemented = RPCGRPC_STATUS_CODE_KEY.int(12)
// INTERNAL
// Stability: development
export let rpcgrpc_status_code_internal = RPCGRPC_STATUS_CODE_KEY.int(13)
// UNAVAILABLE
// Stability: development
export let rpcgrpc_status_code_unavailable = RPCGRPC_STATUS_CODE_KEY.int(14)
// DATA_LOSS
// Stability: development
export let rpcgrpc_status_code_data_loss = RPCGRPC_STATUS_CODE_KEY.int(15)
// UNAUTHENTICATED
// Stability: development
export let rpcgrpc_status_code_unauthenticated = RPCGRPC_STATUS_CODE_KEY.int(16)

// Enum values for rpc.message.type
// sent
// Stability: development
export let rpc_message_type_sent = RPC_MESSAGE_TYPE_KEY.string("SENT")
// received
// Stability: development
export let rpc_message_type_received = RPC_MESSAGE_TYPE_KEY.string("RECEIVED")

// Enum values for rpc.system
// gRPC
// Stability: development
export let rpc_system_grpc = RPC_SYSTEM_KEY.string("grpc")
// Java RMI
// Stability: development
export let rpc_system_java_rmi = RPC_SYSTEM_KEY.string("java_rmi")
// .NET WCF
// Stability: development
export let rpc_system_dotnet_wcf = RPC_SYSTEM_KEY.string("dotnet_wcf")
// Apache Dubbo
// Stability: development
export let rpc_system_apache_dubbo = RPC_SYSTEM_KEY.string("apache_dubbo")
// Connect RPC
// Stability: development
export let rpc_system_connect_rpc = RPC_SYSTEM_KEY.string("connect_rpc")

// Namespace: security_rule
// SecurityRuleCategoryKey is the attribute Key conforming to the
// "security_rule.category" semantic conventions. It represents a categorization
// value keyword used by the entity using the rule for detection of this event.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Attempted Information Leak"
export const SECURITY_RULE_CATEGORY_KEY = ("security_rule.category" as attribute::Key)
// SecurityRuleDescriptionKey is the attribute Key conforming to the
// "security_rule.description" semantic conventions. It represents the
// description of the rule generating the event.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Block requests to public DNS over HTTPS / TLS protocols"
export const SECURITY_RULE_DESCRIPTION_KEY = ("security_rule.description" as attribute::Key)
// SecurityRuleLicenseKey is the attribute Key conforming to the
// "security_rule.license" semantic conventions. It represents the name of the
// license under which the rule used to generate this event is made available.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Apache 2.0"
export const SECURITY_RULE_LICENSE_KEY = ("security_rule.license" as attribute::Key)
// SecurityRuleNameKey is the attribute Key conforming to the
// "security_rule.name" semantic conventions. It represents the name of the rule
// or signature generating the event.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "BLOCK_DNS_over_TLS"
export const SECURITY_RULE_NAME_KEY = ("security_rule.name" as attribute::Key)
// SecurityRuleReferenceKey is the attribute Key conforming to the
// "security_rule.reference" semantic conventions. It represents the reference
// URL to additional information about the rule used to generate this event.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "https://en.wikipedia.org/wiki/DNS_over_TLS"
// Note: The URL can point to the vendor’s documentation about the rule. If
// that’s not available, it can also be a link to a more general page
// describing this type of alert.
export const SECURITY_RULE_REFERENCE_KEY = ("security_rule.reference" as attribute::Key)
// SecurityRuleRulesetNameKey is the attribute Key conforming to the
// "security_rule.ruleset.name" semantic conventions. It represents the name of
// the ruleset, policy, group, or parent category in which the rule used to
// generate this event is a member.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Standard_Protocol_Filters"
export const SECURITY_RULE_RULESET_NAME_KEY = ("security_rule.ruleset.name" as attribute::Key)
// SecurityRuleUUIDKey is the attribute Key conforming to the
// "security_rule.uuid" semantic conventions. It represents a rule ID that is
// unique within the scope of a set or group of agents, observers, or other
// entities using the rule for detection of this event.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "550e8400-e29b-41d4-a716-446655440000", "1100110011"
export const SECURITY_RULE_UUID_KEY = ("security_rule.uuid" as attribute::Key)
// SecurityRuleVersionKey is the attribute Key conforming to the
// "security_rule.version" semantic conventions. It represents the version /
// revision of the rule being used for analysis.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1.0.0"
export const SECURITY_RULE_VERSION_KEY = ("security_rule.version" as attribute::Key)

// SecurityRuleCategory returns an attribute KeyValue conforming to the
// "security_rule.category" semantic conventions. It represents a categorization
// value keyword used by the entity using the rule for detection of this event.
export function security_rule_category(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_CATEGORY_KEY.string(val)
}

// SecurityRuleDescription returns an attribute KeyValue conforming to the
// "security_rule.description" semantic conventions. It represents the
// description of the rule generating the event.
export function security_rule_description(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_DESCRIPTION_KEY.string(val)
}

// SecurityRuleLicense returns an attribute KeyValue conforming to the
// "security_rule.license" semantic conventions. It represents the name of the
// license under which the rule used to generate this event is made available.
export function security_rule_license(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_LICENSE_KEY.string(val)
}

// SecurityRuleName returns an attribute KeyValue conforming to the
// "security_rule.name" semantic conventions. It represents the name of the rule
// or signature generating the event.
export function security_rule_name(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_NAME_KEY.string(val)
}

// SecurityRuleReference returns an attribute KeyValue conforming to the
// "security_rule.reference" semantic conventions. It represents the reference
// URL to additional information about the rule used to generate this event.
export function security_rule_reference(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_REFERENCE_KEY.string(val)
}

// SecurityRuleRulesetName returns an attribute KeyValue conforming to the
// "security_rule.ruleset.name" semantic conventions. It represents the name of
// the ruleset, policy, group, or parent category in which the rule used to
// generate this event is a member.
export function security_rule_ruleset_name(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_RULESET_NAME_KEY.string(val)
}

// SecurityRuleUUID returns an attribute KeyValue conforming to the
// "security_rule.uuid" semantic conventions. It represents a rule ID that is
// unique within the scope of a set or group of agents, observers, or other
// entities using the rule for detection of this event.
export function security_rule_uuid(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_UUID_KEY.string(val)
}

// SecurityRuleVersion returns an attribute KeyValue conforming to the
// "security_rule.version" semantic conventions. It represents the version /
// revision of the rule being used for analysis.
export function security_rule_version(val: string) -> attribute::KeyValue {
    return SECURITY_RULE_VERSION_KEY.string(val)
}

// Namespace: server
// ServerAddressKey is the attribute Key conforming to the "server.address"
// semantic conventions. It represents the server domain name if available
// without reverse DNS lookup; otherwise, IP address or Unix domain socket name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "example.com", "10.1.2.80", "/tmp/my.sock"
// Note: When observed from the client side, and when communicating through an
// intermediary, `server.address` SHOULD represent the server address behind any
// intermediaries, for example proxies, if it's available.
export const SERVER_ADDRESS_KEY = ("server.address" as attribute::Key)
// ServerPortKey is the attribute Key conforming to the "server.port" semantic
// conventions. It represents the server port number.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: 80, 8080, 443
// Note: When observed from the client side, and when communicating through an
// intermediary, `server.port` SHOULD represent the server port behind any
// intermediaries, for example proxies, if it's available.
export const SERVER_PORT_KEY = ("server.port" as attribute::Key)

// ServerAddress returns an attribute KeyValue conforming to the "server.address"
// semantic conventions. It represents the server domain name if available
// without reverse DNS lookup; otherwise, IP address or Unix domain socket name.
export function server_address(val: string) -> attribute::KeyValue {
    return SERVER_ADDRESS_KEY.string(val)
}

// ServerPort returns an attribute KeyValue conforming to the "server.port"
// semantic conventions. It represents the server port number.
export function server_port(val: integer) -> attribute::KeyValue {
    return SERVER_PORT_KEY.int(val)
}

// Namespace: service
// ServiceInstanceIDKey is the attribute Key conforming to the
// "service.instance.id" semantic conventions. It represents the string ID of
// the service instance.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "627cc493-f310-47de-96bd-71410b7dec09"
// Note: MUST be unique for each instance of the same
// `service.namespace,service.name` pair (in other words
// `service.namespace,service.name,service.instance.id` triplet MUST be globally
// unique). The ID helps to
// distinguish instances of the same service that exist at the same time (e.g.
// instances of a horizontally scaled
// service).
//
// Implementations, such as SDKs, are recommended to generate a random Version 1
// or Version 4 [RFC
// 4122] UUID, but are free to use an inherent unique ID as
// the source of
// this value if stability is desirable. In that case, the ID SHOULD be used as
// source of a UUID Version 5 and
// SHOULD use the following UUID as the namespace:
// `4d63009a-8d0f-11ee-aad7-4c796ed8e320`.
//
// UUIDs are typically recommended, as only an opaque value for the purposes of
// identifying a service instance is
// needed. Similar to what can be seen in the man page for the
// [`/etc/machine-id`] file, the underlying
// data, such as pod name and namespace should be treated as confidential, being
// the user's choice to expose it
// or not via another resource attribute.
//
// For applications running behind an application server (like unicorn), we do
// not recommend using one identifier
// for all processes participating in the application. Instead, it's recommended
// each division (e.g. a worker
// thread in unicorn) to have its own instance.id.
//
// It's not recommended for a Collector to set `service.instance.id` if it can't
// unambiguously determine the
// service instance that is generating that telemetry. For instance, creating an
// UUID based on `pod.name` will
// likely be wrong, as the Collector might not know from which container within
// that pod the telemetry originated.
// However, Collectors can set the `service.instance.id` if they can
// unambiguously determine the service instance
// for that telemetry. This is typically the case for scraping receivers, as
// they know the target address and
// port.
//
// [RFC
// 4122]: https://www.ietf.org/rfc/rfc4122.txt
// [`/etc/machine-id`]: https://www.freedesktop.org/software/systemd/man/latest/machine-id.html
export const SERVICE_INSTANCE_ID_KEY = ("service.instance.id" as attribute::Key)
// ServiceNameKey is the attribute Key conforming to the "service.name" semantic
// conventions. It represents the logical name of the service.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "shoppingcart"
// Note: MUST be the same for all instances of horizontally scaled services. If
// the value was not specified, SDKs MUST fallback to `unknown_service:`
// concatenated with [`process.executable.name`], e.g. `unknown_service:bash`.
// If `process.executable.name` is not available, the value MUST be set to
// `unknown_service`.
//
// [`process.executable.name`]: process.md
export const SERVICE_NAME_KEY = ("service.name" as attribute::Key)
// ServiceNamespaceKey is the attribute Key conforming to the
// "service.namespace" semantic conventions. It represents a namespace for
// `service.name`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Shop"
// Note: A string value having a meaning that helps to distinguish a group of
// services, for example the team name that owns a group of services.
// `service.name` is expected to be unique within the same namespace. If
// `service.namespace` is not specified in the Resource then `service.name` is
// expected to be unique for all services that have no explicit namespace
// defined (so the empty/unspecified namespace is simply one more valid
// namespace). Zero-length namespace string is assumed equal to unspecified
// namespace.
export const SERVICE_NAMESPACE_KEY = ("service.namespace" as attribute::Key)
// ServiceVersionKey is the attribute Key conforming to the "service.version"
// semantic conventions. It represents the version string of the service API or
// implementation. The format is not defined by these conventions.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "2.0.0", "a01dbef8a"
export const SERVICE_VERSION_KEY = ("service.version" as attribute::Key)

// ServiceInstanceID returns an attribute KeyValue conforming to the
// "service.instance.id" semantic conventions. It represents the string ID of the
// service instance.
export function service_instance_id(val: string) -> attribute::KeyValue {
    return SERVICE_INSTANCE_ID_KEY.string(val)
}

// ServiceName returns an attribute KeyValue conforming to the "service.name"
// semantic conventions. It represents the logical name of the service.
export function service_name(val: string) -> attribute::KeyValue {
    return SERVICE_NAME_KEY.string(val)
}

// ServiceNamespace returns an attribute KeyValue conforming to the
// "service.namespace" semantic conventions. It represents a namespace for
// `service.name`.
export function service_namespace(val: string) -> attribute::KeyValue {
    return SERVICE_NAMESPACE_KEY.string(val)
}

// ServiceVersion returns an attribute KeyValue conforming to the
// "service.version" semantic conventions. It represents the version string of
// the service API or implementation. The format is not defined by these
// conventions.
export function service_version(val: string) -> attribute::KeyValue {
    return SERVICE_VERSION_KEY.string(val)
}

// Namespace: session
// SessionIDKey is the attribute Key conforming to the "session.id" semantic
// conventions. It represents a unique id to identify a session.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 00112233-4455-6677-8899-aabbccddeeff
export const SESSION_ID_KEY = ("session.id" as attribute::Key)
// SessionPreviousIDKey is the attribute Key conforming to the
// "session.previous_id" semantic conventions. It represents the previous
// `session.id` for this user, when known.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 00112233-4455-6677-8899-aabbccddeeff
export const SESSION_PREVIOUS_ID_KEY = ("session.previous_id" as attribute::Key)

// SessionID returns an attribute KeyValue conforming to the "session.id"
// semantic conventions. It represents a unique id to identify a session.
export function session_id(val: string) -> attribute::KeyValue {
    return SESSION_ID_KEY.string(val)
}

// SessionPreviousID returns an attribute KeyValue conforming to the
// "session.previous_id" semantic conventions. It represents the previous
// `session.id` for this user, when known.
export function session_previous_id(val: string) -> attribute::KeyValue {
    return SESSION_PREVIOUS_ID_KEY.string(val)
}

// Namespace: signalr
// SignalRConnectionStatusKey is the attribute Key conforming to the
// "signalr.connection.status" semantic conventions. It represents the signalR
// HTTP connection closure status.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "app_shutdown", "timeout"
export const SIGNAL_R_CONNECTION_STATUS_KEY = ("signalr.connection.status" as attribute::Key)
// SignalRTransportKey is the attribute Key conforming to the
// "signalr.transport" semantic conventions. It represents the
// [SignalR transport type].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "web_sockets", "long_polling"
//
// [SignalR transport type]: https://github.com/dotnet/aspnetcore/blob/main/src/SignalR/docs/specs/TransportProtocols.md
export const SIGNAL_R_TRANSPORT_KEY = ("signalr.transport" as attribute::Key)

// Enum values for signalr.connection.status
// The connection was closed normally.
// Stability: stable
export let signal_r_connection_status_normal_closure = SIGNAL_R_CONNECTION_STATUS_KEY.string("normal_closure")
// The connection was closed due to a timeout.
// Stability: stable
export let signal_r_connection_status_timeout = SIGNAL_R_CONNECTION_STATUS_KEY.string("timeout")
// The connection was closed because the app is shutting down.
// Stability: stable
export let signal_r_connection_status_app_shutdown = SIGNAL_R_CONNECTION_STATUS_KEY.string("app_shutdown")

// Enum values for signalr.transport
// ServerSentEvents protocol
// Stability: stable
export let signal_r_transport_server_sent_events = SIGNAL_R_TRANSPORT_KEY.string("server_sent_events")
// LongPolling protocol
// Stability: stable
export let signal_r_transport_long_polling = SIGNAL_R_TRANSPORT_KEY.string("long_polling")
// WebSockets protocol
// Stability: stable
export let signal_r_transport_web_sockets = SIGNAL_R_TRANSPORT_KEY.string("web_sockets")

// Namespace: source
// SourceAddressKey is the attribute Key conforming to the "source.address"
// semantic conventions. It represents the source address - domain name if
// available without reverse DNS lookup; otherwise, IP address or Unix domain
// socket name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "source.example.com", "10.1.2.80", "/tmp/my.sock"
// Note: When observed from the destination side, and when communicating through
// an intermediary, `source.address` SHOULD represent the source address behind
// any intermediaries, for example proxies, if it's available.
export const SOURCE_ADDRESS_KEY = ("source.address" as attribute::Key)
// SourcePortKey is the attribute Key conforming to the "source.port" semantic
// conventions. It represents the source port number.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 3389, 2888
export const SOURCE_PORT_KEY = ("source.port" as attribute::Key)

// SourceAddress returns an attribute KeyValue conforming to the "source.address"
// semantic conventions. It represents the source address - domain name if
// available without reverse DNS lookup; otherwise, IP address or Unix domain
// socket name.
export function source_address(val: string) -> attribute::KeyValue {
    return SOURCE_ADDRESS_KEY.string(val)
}

// SourcePort returns an attribute KeyValue conforming to the "source.port"
// semantic conventions. It represents the source port number.
export function source_port(val: integer) -> attribute::KeyValue {
    return SOURCE_PORT_KEY.int(val)
}

// Namespace: system
// SystemCPULogicalNumberKey is the attribute Key conforming to the
// "system.cpu.logical_number" semantic conventions. It represents the
// deprecated, use `cpu.logical_number` instead.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 1
export const SYSTEM_CPU_LOGICAL_NUMBER_KEY = ("system.cpu.logical_number" as attribute::Key)
// SystemDeviceKey is the attribute Key conforming to the "system.device"
// semantic conventions. It represents the device identifier.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "(identifier)"
export const SYSTEM_DEVICE_KEY = ("system.device" as attribute::Key)
// SystemFilesystemModeKey is the attribute Key conforming to the
// "system.filesystem.mode" semantic conventions. It represents the filesystem
// mode.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "rw, ro"
export const SYSTEM_FILESYSTEM_MODE_KEY = ("system.filesystem.mode" as attribute::Key)
// SystemFilesystemMountpointKey is the attribute Key conforming to the
// "system.filesystem.mountpoint" semantic conventions. It represents the
// filesystem mount path.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/mnt/data"
export const SYSTEM_FILESYSTEM_MOUNTPOINT_KEY = ("system.filesystem.mountpoint" as attribute::Key)
// SystemFilesystemStateKey is the attribute Key conforming to the
// "system.filesystem.state" semantic conventions. It represents the filesystem
// state.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "used"
export const SYSTEM_FILESYSTEM_STATE_KEY = ("system.filesystem.state" as attribute::Key)
// SystemFilesystemTypeKey is the attribute Key conforming to the
// "system.filesystem.type" semantic conventions. It represents the filesystem
// type.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "ext4"
export const SYSTEM_FILESYSTEM_TYPE_KEY = ("system.filesystem.type" as attribute::Key)
// SystemMemoryStateKey is the attribute Key conforming to the
// "system.memory.state" semantic conventions. It represents the memory state.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "free", "cached"
export const SYSTEM_MEMORY_STATE_KEY = ("system.memory.state" as attribute::Key)
// SystemPagingDirectionKey is the attribute Key conforming to the
// "system.paging.direction" semantic conventions. It represents the paging
// access direction.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "in"
export const SYSTEM_PAGING_DIRECTION_KEY = ("system.paging.direction" as attribute::Key)
// SystemPagingStateKey is the attribute Key conforming to the
// "system.paging.state" semantic conventions. It represents the memory paging
// state.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "free"
export const SYSTEM_PAGING_STATE_KEY = ("system.paging.state" as attribute::Key)
// SystemPagingTypeKey is the attribute Key conforming to the
// "system.paging.type" semantic conventions. It represents the memory paging
// type.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "minor"
export const SYSTEM_PAGING_TYPE_KEY = ("system.paging.type" as attribute::Key)
// SystemProcessStatusKey is the attribute Key conforming to the
// "system.process.status" semantic conventions. It represents the process
// state, e.g., [Linux Process State Codes].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "running"
//
// [Linux Process State Codes]: https://man7.org/linux/man-pages/man1/ps.1.html#PROCESS_STATE_CODES
export const SYSTEM_PROCESS_STATUS_KEY = ("system.process.status" as attribute::Key)

// SystemCPULogicalNumber returns an attribute KeyValue conforming to the
// "system.cpu.logical_number" semantic conventions. It represents the
// deprecated, use `cpu.logical_number` instead.
export function system_cpu_logical_number(val: integer) -> attribute::KeyValue {
    return SYSTEM_CPU_LOGICAL_NUMBER_KEY.int(val)
}

// SystemDevice returns an attribute KeyValue conforming to the "system.device"
// semantic conventions. It represents the device identifier.
export function system_device(val: string) -> attribute::KeyValue {
    return SYSTEM_DEVICE_KEY.string(val)
}

// SystemFilesystemMode returns an attribute KeyValue conforming to the
// "system.filesystem.mode" semantic conventions. It represents the filesystem
// mode.
export function system_filesystem_mode(val: string) -> attribute::KeyValue {
    return SYSTEM_FILESYSTEM_MODE_KEY.string(val)
}

// SystemFilesystemMountpoint returns an attribute KeyValue conforming to the
// "system.filesystem.mountpoint" semantic conventions. It represents the
// filesystem mount path.
export function system_filesystem_mountpoint(val: string) -> attribute::KeyValue {
    return SYSTEM_FILESYSTEM_MOUNTPOINT_KEY.string(val)
}

// Enum values for system.filesystem.state
// used
// Stability: development
export let system_filesystem_state_used = SYSTEM_FILESYSTEM_STATE_KEY.string("used")
// free
// Stability: development
export let system_filesystem_state_free = SYSTEM_FILESYSTEM_STATE_KEY.string("free")
// reserved
// Stability: development
export let system_filesystem_state_reserved = SYSTEM_FILESYSTEM_STATE_KEY.string("reserved")

// Enum values for system.filesystem.type
// fat32
// Stability: development
export let system_filesystem_type_fat32 = SYSTEM_FILESYSTEM_TYPE_KEY.string("fat32")
// exfat
// Stability: development
export let system_filesystem_type_exfat = SYSTEM_FILESYSTEM_TYPE_KEY.string("exfat")
// ntfs
// Stability: development
export let system_filesystem_type_ntfs = SYSTEM_FILESYSTEM_TYPE_KEY.string("ntfs")
// refs
// Stability: development
export let system_filesystem_type_refs = SYSTEM_FILESYSTEM_TYPE_KEY.string("refs")
// hfsplus
// Stability: development
export let system_filesystem_type_hfsplus = SYSTEM_FILESYSTEM_TYPE_KEY.string("hfsplus")
// ext4
// Stability: development
export let system_filesystem_type_ext4 = SYSTEM_FILESYSTEM_TYPE_KEY.string("ext4")

// Enum values for system.memory.state
// Actual used virtual memory in bytes.
// Stability: development
export let system_memory_state_used = SYSTEM_MEMORY_STATE_KEY.string("used")
// free
// Stability: development
export let system_memory_state_free = SYSTEM_MEMORY_STATE_KEY.string("free")
// buffers
// Stability: development
export let system_memory_state_buffers = SYSTEM_MEMORY_STATE_KEY.string("buffers")
// cached
// Stability: development
export let system_memory_state_cached = SYSTEM_MEMORY_STATE_KEY.string("cached")

// Enum values for system.paging.direction
// in
// Stability: development
export let system_paging_direction_in = SYSTEM_PAGING_DIRECTION_KEY.string("in")
// out
// Stability: development
export let system_paging_direction_out = SYSTEM_PAGING_DIRECTION_KEY.string("out")

// Enum values for system.paging.state
// used
// Stability: development
export let system_paging_state_used = SYSTEM_PAGING_STATE_KEY.string("used")
// free
// Stability: development
export let system_paging_state_free = SYSTEM_PAGING_STATE_KEY.string("free")

// Enum values for system.paging.type
// major
// Stability: development
export let system_paging_type_major = SYSTEM_PAGING_TYPE_KEY.string("major")
// minor
// Stability: development
export let system_paging_type_minor = SYSTEM_PAGING_TYPE_KEY.string("minor")

// Enum values for system.process.status
// running
// Stability: development
export let system_process_status_running = SYSTEM_PROCESS_STATUS_KEY.string("running")
// sleeping
// Stability: development
export let system_process_status_sleeping = SYSTEM_PROCESS_STATUS_KEY.string("sleeping")
// stopped
// Stability: development
export let system_process_status_stopped = SYSTEM_PROCESS_STATUS_KEY.string("stopped")
// defunct
// Stability: development
export let system_process_status_defunct = SYSTEM_PROCESS_STATUS_KEY.string("defunct")

// Namespace: telemetry
// TelemetryDistroNameKey is the attribute Key conforming to the
// "telemetry.distro.name" semantic conventions. It represents the name of the
// auto instrumentation agent or distribution, if used.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "parts-unlimited-java"
// Note: Official auto instrumentation agents and distributions SHOULD set the
// `telemetry.distro.name` attribute to
// a string starting with `opentelemetry-`, e.g.
// `opentelemetry-java-instrumentation`.
export const TELEMETRY_DISTRO_NAME_KEY = ("telemetry.distro.name" as attribute::Key)
// TelemetryDistroVersionKey is the attribute Key conforming to the
// "telemetry.distro.version" semantic conventions. It represents the version
// string of the auto instrumentation agent or distribution, if used.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1.2.3"
export const TELEMETRY_DISTRO_VERSION_KEY = ("telemetry.distro.version" as attribute::Key)
// TelemetrySDKLanguageKey is the attribute Key conforming to the
// "telemetry.sdk.language" semantic conventions. It represents the language of
// the telemetry SDK.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples:
export const TELEMETRY_SDK_LANGUAGE_KEY = ("telemetry.sdk.language" as attribute::Key)
// TelemetrySDKNameKey is the attribute Key conforming to the
// "telemetry.sdk.name" semantic conventions. It represents the name of the
// telemetry SDK as defined above.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "opentelemetry"
// Note: The OpenTelemetry SDK MUST set the `telemetry.sdk.name` attribute to
// `opentelemetry`.
// If another SDK, like a fork or a vendor-provided implementation, is used,
// this SDK MUST set the
// `telemetry.sdk.name` attribute to the fully-qualified class or module name of
// this SDK's main entry point
// or another suitable identifier depending on the language.
// The identifier `opentelemetry` is reserved and MUST NOT be used in this case.
// All custom identifiers SHOULD be stable across different versions of an
// implementation.
export const TELEMETRY_SDK_NAME_KEY = ("telemetry.sdk.name" as attribute::Key)
// TelemetrySDKVersionKey is the attribute Key conforming to the
// "telemetry.sdk.version" semantic conventions. It represents the version
// string of the telemetry SDK.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "1.2.3"
export const TELEMETRY_SDK_VERSION_KEY = ("telemetry.sdk.version" as attribute::Key)

// TelemetryDistroName returns an attribute KeyValue conforming to the
// "telemetry.distro.name" semantic conventions. It represents the name of the
// auto instrumentation agent or distribution, if used.
export function telemetry_distro_name(val: string) -> attribute::KeyValue {
    return TELEMETRY_DISTRO_NAME_KEY.string(val)
}

// TelemetryDistroVersion returns an attribute KeyValue conforming to the
// "telemetry.distro.version" semantic conventions. It represents the version
// string of the auto instrumentation agent or distribution, if used.
export function telemetry_distro_version(val: string) -> attribute::KeyValue {
    return TELEMETRY_DISTRO_VERSION_KEY.string(val)
}

// TelemetrySDKName returns an attribute KeyValue conforming to the
// "telemetry.sdk.name" semantic conventions. It represents the name of the
// telemetry SDK as defined above.
export function telemetry_sdk_name(val: string) -> attribute::KeyValue {
    return TELEMETRY_SDK_NAME_KEY.string(val)
}

// TelemetrySDKVersion returns an attribute KeyValue conforming to the
// "telemetry.sdk.version" semantic conventions. It represents the version string
// of the telemetry SDK.
export function telemetry_sdk_version(val: string) -> attribute::KeyValue {
    return TELEMETRY_SDK_VERSION_KEY.string(val)
}

// Enum values for telemetry.sdk.language
// cpp
// Stability: stable
export let telemetry_sdk_language_cpp = TELEMETRY_SDK_LANGUAGE_KEY.string("cpp")
// dotnet
// Stability: stable
export let telemetry_sdk_language_dotnet = TELEMETRY_SDK_LANGUAGE_KEY.string("dotnet")
// erlang
// Stability: stable
export let telemetry_sdk_language_erlang = TELEMETRY_SDK_LANGUAGE_KEY.string("erlang")
// go
// Stability: stable
export let telemetry_sdk_language_go = TELEMETRY_SDK_LANGUAGE_KEY.string("go")
// java
// Stability: stable
export let telemetry_sdk_language_java = TELEMETRY_SDK_LANGUAGE_KEY.string("java")
// nodejs
// Stability: stable
export let telemetry_sdk_language_nodejs = TELEMETRY_SDK_LANGUAGE_KEY.string("nodejs")
// php
// Stability: stable
export let telemetry_sdk_language_php = TELEMETRY_SDK_LANGUAGE_KEY.string("php")
// python
// Stability: stable
export let telemetry_sdk_language_python = TELEMETRY_SDK_LANGUAGE_KEY.string("python")
// ruby
// Stability: stable
export let telemetry_sdk_language_ruby = TELEMETRY_SDK_LANGUAGE_KEY.string("ruby")
// rust
// Stability: stable
export let telemetry_sdk_language_rust = TELEMETRY_SDK_LANGUAGE_KEY.string("rust")
// swift
// Stability: stable
export let telemetry_sdk_language_swift = TELEMETRY_SDK_LANGUAGE_KEY.string("swift")
// webjs
// Stability: stable
export let telemetry_sdk_language_web_js = TELEMETRY_SDK_LANGUAGE_KEY.string("webjs")

// Namespace: test
// TestCaseNameKey is the attribute Key conforming to the "test.case.name"
// semantic conventions. It represents the fully qualified human readable name
// of the [test case].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "org.example.TestCase1.test1", "example/tests/TestCase1.test1",
// "ExampleTestCase1_test1"
//
// [test case]: https://wikipedia.org/wiki/Test_case
export const TEST_CASE_NAME_KEY = ("test.case.name" as attribute::Key)
// TestCaseResultStatusKey is the attribute Key conforming to the
// "test.case.result.status" semantic conventions. It represents the status of
// the actual test case result from test execution.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "pass", "fail"
export const TEST_CASE_RESULT_STATUS_KEY = ("test.case.result.status" as attribute::Key)
// TestSuiteNameKey is the attribute Key conforming to the "test.suite.name"
// semantic conventions. It represents the human readable name of a [test suite]
// .
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "TestSuite1"
//
// [test suite]: https://wikipedia.org/wiki/Test_suite
export const TEST_SUITE_NAME_KEY = ("test.suite.name" as attribute::Key)
// TestSuiteRunStatusKey is the attribute Key conforming to the
// "test.suite.run.status" semantic conventions. It represents the status of the
// test suite run.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "success", "failure", "skipped", "aborted", "timed_out",
// "in_progress"
export const TEST_SUITE_RUN_STATUS_KEY = ("test.suite.run.status" as attribute::Key)

// TestCaseName returns an attribute KeyValue conforming to the "test.case.name"
// semantic conventions. It represents the fully qualified human readable name of
// the [test case].
//
// [test case]: https://wikipedia.org/wiki/Test_case
export function test_case_name(val: string) -> attribute::KeyValue {
    return TEST_CASE_NAME_KEY.string(val)
}

// TestSuiteName returns an attribute KeyValue conforming to the
// "test.suite.name" semantic conventions. It represents the human readable name
// of a [test suite].
//
// [test suite]: https://wikipedia.org/wiki/Test_suite
export function test_suite_name(val: string) -> attribute::KeyValue {
    return TEST_SUITE_NAME_KEY.string(val)
}

// Enum values for test.case.result.status
// pass
// Stability: development
export let test_case_result_status_pass = TEST_CASE_RESULT_STATUS_KEY.string("pass")
// fail
// Stability: development
export let test_case_result_status_fail = TEST_CASE_RESULT_STATUS_KEY.string("fail")

// Enum values for test.suite.run.status
// success
// Stability: development
export let test_suite_run_status_success = TEST_SUITE_RUN_STATUS_KEY.string("success")
// failure
// Stability: development
export let test_suite_run_status_failure = TEST_SUITE_RUN_STATUS_KEY.string("failure")
// skipped
// Stability: development
export let test_suite_run_status_skipped = TEST_SUITE_RUN_STATUS_KEY.string("skipped")
// aborted
// Stability: development
export let test_suite_run_status_aborted = TEST_SUITE_RUN_STATUS_KEY.string("aborted")
// timed_out
// Stability: development
export let test_suite_run_status_timed_out = TEST_SUITE_RUN_STATUS_KEY.string("timed_out")
// in_progress
// Stability: development
export let test_suite_run_status_in_progress = TEST_SUITE_RUN_STATUS_KEY.string("in_progress")

// Namespace: thread
// ThreadIDKey is the attribute Key conforming to the "thread.id" semantic
// conventions. It represents the current "managed" thread ID (as opposed to OS
// thread ID).
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
export const THREAD_ID_KEY = ("thread.id" as attribute::Key)
// ThreadNameKey is the attribute Key conforming to the "thread.name" semantic
// conventions. It represents the current thread name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: main
export const THREAD_NAME_KEY = ("thread.name" as attribute::Key)

// ThreadID returns an attribute KeyValue conforming to the "thread.id" semantic
// conventions. It represents the current "managed" thread ID (as opposed to OS
// thread ID).
export function thread_id(val: integer) -> attribute::KeyValue {
    return THREAD_ID_KEY.int(val)
}

// ThreadName returns an attribute KeyValue conforming to the "thread.name"
// semantic conventions. It represents the current thread name.
export function thread_name(val: string) -> attribute::KeyValue {
    return THREAD_NAME_KEY.string(val)
}

// Namespace: tls
// TLSCipherKey is the attribute Key conforming to the "tls.cipher" semantic
// conventions. It represents the string indicating the [cipher] used during the
// current connection.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "TLS_RSA_WITH_3DES_EDE_CBC_SHA",
// "TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256"
// Note: The values allowed for `tls.cipher` MUST be one of the `Descriptions`
// of the [registered TLS Cipher Suits].
//
// [cipher]: https://datatracker.ietf.org/doc/html/rfc5246#appendix-A.5
// [registered TLS Cipher Suits]: https://www.iana.org/assignments/tls-parameters/tls-parameters.xhtml#table-tls-parameters-4
export const TLS_CIPHER_KEY = ("tls.cipher" as attribute::Key)
// TLSClientCertificateKey is the attribute Key conforming to the
// "tls.client.certificate" semantic conventions. It represents the PEM-encoded
// stand-alone certificate offered by the client. This is usually
// mutually-exclusive of `client.certificate_chain` since this value also exists
// in that list.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "MII..."
export const TLS_CLIENT_CERTIFICATE_KEY = ("tls.client.certificate" as attribute::Key)
// TLSClientCertificateChainKey is the attribute Key conforming to the
// "tls.client.certificate_chain" semantic conventions. It represents the array
// of PEM-encoded certificates that make up the certificate chain offered by the
// client. This is usually mutually-exclusive of `client.certificate` since that
// value should be the first certificate in the chain.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "MII...", "MI..."
export const TLS_CLIENT_CERTIFICATE_CHAIN_KEY = ("tls.client.certificate_chain" as attribute::Key)
// TLSClientHashMd5Key is the attribute Key conforming to the
// "tls.client.hash.md5" semantic conventions. It represents the certificate
// fingerprint using the MD5 digest of DER-encoded version of certificate
// offered by the client. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0F76C7F2C55BFD7D8E8B8F4BFBF0C9EC"
export const TLS_CLIENT_HASH_MD5_KEY = ("tls.client.hash.md5" as attribute::Key)
// TLSClientHashSha1Key is the attribute Key conforming to the
// "tls.client.hash.sha1" semantic conventions. It represents the certificate
// fingerprint using the SHA1 digest of DER-encoded version of certificate
// offered by the client. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "9E393D93138888D288266C2D915214D1D1CCEB2A"
export const TLS_CLIENT_HASH_SHA1_KEY = ("tls.client.hash.sha1" as attribute::Key)
// TLSClientHashSha256Key is the attribute Key conforming to the
// "tls.client.hash.sha256" semantic conventions. It represents the certificate
// fingerprint using the SHA256 digest of DER-encoded version of certificate
// offered by the client. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0687F666A054EF17A08E2F2162EAB4CBC0D265E1D7875BE74BF3C712CA92DAF0"
export const TLS_CLIENT_HASH_SHA256_KEY = ("tls.client.hash.sha256" as attribute::Key)
// TLSClientIssuerKey is the attribute Key conforming to the "tls.client.issuer"
// semantic conventions. It represents the distinguished name of [subject] of
// the issuer of the x.509 certificate presented by the client.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CN=Example Root CA, OU=Infrastructure Team, DC=example, DC=com"
//
// [subject]: https://datatracker.ietf.org/doc/html/rfc5280#section-4.1.2.6
export const TLS_CLIENT_ISSUER_KEY = ("tls.client.issuer" as attribute::Key)
// TLSClientJa3Key is the attribute Key conforming to the "tls.client.ja3"
// semantic conventions. It represents a hash that identifies clients based on
// how they perform an SSL/TLS handshake.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "d4e5b18d6b55c71272893221c96ba240"
export const TLS_CLIENT_JA3_KEY = ("tls.client.ja3" as attribute::Key)
// TLSClientNotAfterKey is the attribute Key conforming to the
// "tls.client.not_after" semantic conventions. It represents the date/Time
// indicating when client certificate is no longer considered valid.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021-01-01T00:00:00.000Z"
export const TLS_CLIENT_NOT_AFTER_KEY = ("tls.client.not_after" as attribute::Key)
// TLSClientNotBeforeKey is the attribute Key conforming to the
// "tls.client.not_before" semantic conventions. It represents the date/Time
// indicating when client certificate is first considered valid.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1970-01-01T00:00:00.000Z"
export const TLS_CLIENT_NOT_BEFORE_KEY = ("tls.client.not_before" as attribute::Key)
// TLSClientSubjectKey is the attribute Key conforming to the
// "tls.client.subject" semantic conventions. It represents the distinguished
// name of subject of the x.509 certificate presented by the client.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CN=myclient, OU=Documentation Team, DC=example, DC=com"
export const TLS_CLIENT_SUBJECT_KEY = ("tls.client.subject" as attribute::Key)
// TLSClientSupportedCiphersKey is the attribute Key conforming to the
// "tls.client.supported_ciphers" semantic conventions. It represents the array
// of ciphers offered by the client during the client hello.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
// "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384"
export const TLS_CLIENT_SUPPORTED_CIPHERS_KEY = ("tls.client.supported_ciphers" as attribute::Key)
// TLSCurveKey is the attribute Key conforming to the "tls.curve" semantic
// conventions. It represents the string indicating the curve used for the given
// cipher, when applicable.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "secp256r1"
export const TLS_CURVE_KEY = ("tls.curve" as attribute::Key)
// TLSEstablishedKey is the attribute Key conforming to the "tls.established"
// semantic conventions. It represents the boolean flag indicating if the TLS
// negotiation was successful and transitioned to an encrypted tunnel.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: true
export const TLS_ESTABLISHED_KEY = ("tls.established" as attribute::Key)
// TLSNextProtocolKey is the attribute Key conforming to the "tls.next_protocol"
// semantic conventions. It represents the string indicating the protocol being
// tunneled. Per the values in the [IANA registry], this string should be lower
// case.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "http/1.1"
//
// [IANA registry]: https://www.iana.org/assignments/tls-extensiontype-values/tls-extensiontype-values.xhtml#alpn-protocol-ids
export const TLS_NEXT_PROTOCOL_KEY = ("tls.next_protocol" as attribute::Key)
// TLSProtocolNameKey is the attribute Key conforming to the "tls.protocol.name"
// semantic conventions. It represents the normalized lowercase protocol name
// parsed from original string of the negotiated [SSL/TLS protocol version].
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
//
// [SSL/TLS protocol version]: https://docs.openssl.org/1.1.1/man3/SSL_get_version/#return-values
export const TLS_PROTOCOL_NAME_KEY = ("tls.protocol.name" as attribute::Key)
// TLSProtocolVersionKey is the attribute Key conforming to the
// "tls.protocol.version" semantic conventions. It represents the numeric part
// of the version parsed from the original string of the negotiated
// [SSL/TLS protocol version].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1.2", "3"
//
// [SSL/TLS protocol version]: https://docs.openssl.org/1.1.1/man3/SSL_get_version/#return-values
export const TLS_PROTOCOL_VERSION_KEY = ("tls.protocol.version" as attribute::Key)
// TLSResumedKey is the attribute Key conforming to the "tls.resumed" semantic
// conventions. It represents the boolean flag indicating if this TLS connection
// was resumed from an existing TLS negotiation.
//
// Type: boolean
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: true
export const TLS_RESUMED_KEY = ("tls.resumed" as attribute::Key)
// TLSServerCertificateKey is the attribute Key conforming to the
// "tls.server.certificate" semantic conventions. It represents the PEM-encoded
// stand-alone certificate offered by the server. This is usually
// mutually-exclusive of `server.certificate_chain` since this value also exists
// in that list.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "MII..."
export const TLS_SERVER_CERTIFICATE_KEY = ("tls.server.certificate" as attribute::Key)
// TLSServerCertificateChainKey is the attribute Key conforming to the
// "tls.server.certificate_chain" semantic conventions. It represents the array
// of PEM-encoded certificates that make up the certificate chain offered by the
// server. This is usually mutually-exclusive of `server.certificate` since that
// value should be the first certificate in the chain.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "MII...", "MI..."
export const TLS_SERVER_CERTIFICATE_CHAIN_KEY = ("tls.server.certificate_chain" as attribute::Key)
// TLSServerHashMd5Key is the attribute Key conforming to the
// "tls.server.hash.md5" semantic conventions. It represents the certificate
// fingerprint using the MD5 digest of DER-encoded version of certificate
// offered by the server. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0F76C7F2C55BFD7D8E8B8F4BFBF0C9EC"
export const TLS_SERVER_HASH_MD5_KEY = ("tls.server.hash.md5" as attribute::Key)
// TLSServerHashSha1Key is the attribute Key conforming to the
// "tls.server.hash.sha1" semantic conventions. It represents the certificate
// fingerprint using the SHA1 digest of DER-encoded version of certificate
// offered by the server. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "9E393D93138888D288266C2D915214D1D1CCEB2A"
export const TLS_SERVER_HASH_SHA1_KEY = ("tls.server.hash.sha1" as attribute::Key)
// TLSServerHashSha256Key is the attribute Key conforming to the
// "tls.server.hash.sha256" semantic conventions. It represents the certificate
// fingerprint using the SHA256 digest of DER-encoded version of certificate
// offered by the server. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "0687F666A054EF17A08E2F2162EAB4CBC0D265E1D7875BE74BF3C712CA92DAF0"
export const TLS_SERVER_HASH_SHA256_KEY = ("tls.server.hash.sha256" as attribute::Key)
// TLSServerIssuerKey is the attribute Key conforming to the "tls.server.issuer"
// semantic conventions. It represents the distinguished name of [subject] of
// the issuer of the x.509 certificate presented by the client.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CN=Example Root CA, OU=Infrastructure Team, DC=example, DC=com"
//
// [subject]: https://datatracker.ietf.org/doc/html/rfc5280#section-4.1.2.6
export const TLS_SERVER_ISSUER_KEY = ("tls.server.issuer" as attribute::Key)
// TLSServerJa3sKey is the attribute Key conforming to the "tls.server.ja3s"
// semantic conventions. It represents a hash that identifies servers based on
// how they perform an SSL/TLS handshake.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "d4e5b18d6b55c71272893221c96ba240"
export const TLS_SERVER_JA3S_KEY = ("tls.server.ja3s" as attribute::Key)
// TLSServerNotAfterKey is the attribute Key conforming to the
// "tls.server.not_after" semantic conventions. It represents the date/Time
// indicating when server certificate is no longer considered valid.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "2021-01-01T00:00:00.000Z"
export const TLS_SERVER_NOT_AFTER_KEY = ("tls.server.not_after" as attribute::Key)
// TLSServerNotBeforeKey is the attribute Key conforming to the
// "tls.server.not_before" semantic conventions. It represents the date/Time
// indicating when server certificate is first considered valid.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "1970-01-01T00:00:00.000Z"
export const TLS_SERVER_NOT_BEFORE_KEY = ("tls.server.not_before" as attribute::Key)
// TLSServerSubjectKey is the attribute Key conforming to the
// "tls.server.subject" semantic conventions. It represents the distinguished
// name of subject of the x.509 certificate presented by the server.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "CN=myserver, OU=Documentation Team, DC=example, DC=com"
export const TLS_SERVER_SUBJECT_KEY = ("tls.server.subject" as attribute::Key)

// TLSCipher returns an attribute KeyValue conforming to the "tls.cipher"
// semantic conventions. It represents the string indicating the [cipher] used
// during the current connection.
//
// [cipher]: https://datatracker.ietf.org/doc/html/rfc5246#appendix-A.5
export function tls_cipher(val: string) -> attribute::KeyValue {
    return TLS_CIPHER_KEY.string(val)
}

// TLSClientCertificate returns an attribute KeyValue conforming to the
// "tls.client.certificate" semantic conventions. It represents the PEM-encoded
// stand-alone certificate offered by the client. This is usually
// mutually-exclusive of `client.certificate_chain` since this value also exists
// in that list.
export function tls_client_certificate(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_CERTIFICATE_KEY.string(val)
}

// TLSClientCertificateChain returns an attribute KeyValue conforming to the
// "tls.client.certificate_chain" semantic conventions. It represents the array
// of PEM-encoded certificates that make up the certificate chain offered by the
// client. This is usually mutually-exclusive of `client.certificate` since that
// value should be the first certificate in the chain.
export function tls_client_certificate_chain(val: [string]...) -> attribute::KeyValue {
    return TLS_CLIENT_CERTIFICATE_CHAIN_KEY.string_slice(val)
}

// TLSClientHashMd5 returns an attribute KeyValue conforming to the
// "tls.client.hash.md5" semantic conventions. It represents the certificate
// fingerprint using the MD5 digest of DER-encoded version of certificate offered
// by the client. For consistency with other hash values, this value should be
// formatted as an uppercase hash.
export function tls_client_hash_md5(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_HASH_MD5_KEY.string(val)
}

// TLSClientHashSha1 returns an attribute KeyValue conforming to the
// "tls.client.hash.sha1" semantic conventions. It represents the certificate
// fingerprint using the SHA1 digest of DER-encoded version of certificate
// offered by the client. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
export function tls_client_hash_sha1(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_HASH_SHA1_KEY.string(val)
}

// TLSClientHashSha256 returns an attribute KeyValue conforming to the
// "tls.client.hash.sha256" semantic conventions. It represents the certificate
// fingerprint using the SHA256 digest of DER-encoded version of certificate
// offered by the client. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
export function tls_client_hash_sha256(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_HASH_SHA256_KEY.string(val)
}

// TLSClientIssuer returns an attribute KeyValue conforming to the
// "tls.client.issuer" semantic conventions. It represents the distinguished name
// of [subject] of the issuer of the x.509 certificate presented by the client.
//
// [subject]: https://datatracker.ietf.org/doc/html/rfc5280#section-4.1.2.6
export function tls_client_issuer(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_ISSUER_KEY.string(val)
}

// TLSClientJa3 returns an attribute KeyValue conforming to the "tls.client.ja3"
// semantic conventions. It represents a hash that identifies clients based on
// how they perform an SSL/TLS handshake.
export function tls_client_ja3(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_JA3_KEY.string(val)
}

// TLSClientNotAfter returns an attribute KeyValue conforming to the
// "tls.client.not_after" semantic conventions. It represents the date/Time
// indicating when client certificate is no longer considered valid.
export function tls_client_not_after(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_NOT_AFTER_KEY.string(val)
}

// TLSClientNotBefore returns an attribute KeyValue conforming to the
// "tls.client.not_before" semantic conventions. It represents the date/Time
// indicating when client certificate is first considered valid.
export function tls_client_not_before(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_NOT_BEFORE_KEY.string(val)
}

// TLSClientSubject returns an attribute KeyValue conforming to the
// "tls.client.subject" semantic conventions. It represents the distinguished
// name of subject of the x.509 certificate presented by the client.
export function tls_client_subject(val: string) -> attribute::KeyValue {
    return TLS_CLIENT_SUBJECT_KEY.string(val)
}

// TLSClientSupportedCiphers returns an attribute KeyValue conforming to the
// "tls.client.supported_ciphers" semantic conventions. It represents the array
// of ciphers offered by the client during the client hello.
export function tls_client_supported_ciphers(val: [string]...) -> attribute::KeyValue {
    return TLS_CLIENT_SUPPORTED_CIPHERS_KEY.string_slice(val)
}

// TLSCurve returns an attribute KeyValue conforming to the "tls.curve" semantic
// conventions. It represents the string indicating the curve used for the given
// cipher, when applicable.
export function tls_curve(val: string) -> attribute::KeyValue {
    return TLS_CURVE_KEY.string(val)
}

// TLSEstablished returns an attribute KeyValue conforming to the
// "tls.established" semantic conventions. It represents the boolean flag
// indicating if the TLS negotiation was successful and transitioned to an
// encrypted tunnel.
export function tls_established(val: boolean) -> attribute::KeyValue {
    return TLS_ESTABLISHED_KEY.bool(val)
}

// TLSNextProtocol returns an attribute KeyValue conforming to the
// "tls.next_protocol" semantic conventions. It represents the string indicating
// the protocol being tunneled. Per the values in the [IANA registry], this
// string should be lower case.
//
// [IANA registry]: https://www.iana.org/assignments/tls-extensiontype-values/tls-extensiontype-values.xhtml#alpn-protocol-ids
export function tls_next_protocol(val: string) -> attribute::KeyValue {
    return TLS_NEXT_PROTOCOL_KEY.string(val)
}

// TLSProtocolVersion returns an attribute KeyValue conforming to the
// "tls.protocol.version" semantic conventions. It represents the numeric part of
// the version parsed from the original string of the negotiated
// [SSL/TLS protocol version].
//
// [SSL/TLS protocol version]: https://docs.openssl.org/1.1.1/man3/SSL_get_version/#return-values
export function tls_protocol_version(val: string) -> attribute::KeyValue {
    return TLS_PROTOCOL_VERSION_KEY.string(val)
}

// TLSResumed returns an attribute KeyValue conforming to the "tls.resumed"
// semantic conventions. It represents the boolean flag indicating if this TLS
// connection was resumed from an existing TLS negotiation.
export function tls_resumed(val: boolean) -> attribute::KeyValue {
    return TLS_RESUMED_KEY.bool(val)
}

// TLSServerCertificate returns an attribute KeyValue conforming to the
// "tls.server.certificate" semantic conventions. It represents the PEM-encoded
// stand-alone certificate offered by the server. This is usually
// mutually-exclusive of `server.certificate_chain` since this value also exists
// in that list.
export function tls_server_certificate(val: string) -> attribute::KeyValue {
    return TLS_SERVER_CERTIFICATE_KEY.string(val)
}

// TLSServerCertificateChain returns an attribute KeyValue conforming to the
// "tls.server.certificate_chain" semantic conventions. It represents the array
// of PEM-encoded certificates that make up the certificate chain offered by the
// server. This is usually mutually-exclusive of `server.certificate` since that
// value should be the first certificate in the chain.
export function tls_server_certificate_chain(val: [string]...) -> attribute::KeyValue {
    return TLS_SERVER_CERTIFICATE_CHAIN_KEY.string_slice(val)
}

// TLSServerHashMd5 returns an attribute KeyValue conforming to the
// "tls.server.hash.md5" semantic conventions. It represents the certificate
// fingerprint using the MD5 digest of DER-encoded version of certificate offered
// by the server. For consistency with other hash values, this value should be
// formatted as an uppercase hash.
export function tls_server_hash_md5(val: string) -> attribute::KeyValue {
    return TLS_SERVER_HASH_MD5_KEY.string(val)
}

// TLSServerHashSha1 returns an attribute KeyValue conforming to the
// "tls.server.hash.sha1" semantic conventions. It represents the certificate
// fingerprint using the SHA1 digest of DER-encoded version of certificate
// offered by the server. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
export function tls_server_hash_sha1(val: string) -> attribute::KeyValue {
    return TLS_SERVER_HASH_SHA1_KEY.string(val)
}

// TLSServerHashSha256 returns an attribute KeyValue conforming to the
// "tls.server.hash.sha256" semantic conventions. It represents the certificate
// fingerprint using the SHA256 digest of DER-encoded version of certificate
// offered by the server. For consistency with other hash values, this value
// should be formatted as an uppercase hash.
export function tls_server_hash_sha256(val: string) -> attribute::KeyValue {
    return TLS_SERVER_HASH_SHA256_KEY.string(val)
}

// TLSServerIssuer returns an attribute KeyValue conforming to the
// "tls.server.issuer" semantic conventions. It represents the distinguished name
// of [subject] of the issuer of the x.509 certificate presented by the client.
//
// [subject]: https://datatracker.ietf.org/doc/html/rfc5280#section-4.1.2.6
export function tls_server_issuer(val: string) -> attribute::KeyValue {
    return TLS_SERVER_ISSUER_KEY.string(val)
}

// TLSServerJa3s returns an attribute KeyValue conforming to the
// "tls.server.ja3s" semantic conventions. It represents a hash that identifies
// servers based on how they perform an SSL/TLS handshake.
export function tls_server_ja3s(val: string) -> attribute::KeyValue {
    return TLS_SERVER_JA3S_KEY.string(val)
}

// TLSServerNotAfter returns an attribute KeyValue conforming to the
// "tls.server.not_after" semantic conventions. It represents the date/Time
// indicating when server certificate is no longer considered valid.
export function tls_server_not_after(val: string) -> attribute::KeyValue {
    return TLS_SERVER_NOT_AFTER_KEY.string(val)
}

// TLSServerNotBefore returns an attribute KeyValue conforming to the
// "tls.server.not_before" semantic conventions. It represents the date/Time
// indicating when server certificate is first considered valid.
export function tls_server_not_before(val: string) -> attribute::KeyValue {
    return TLS_SERVER_NOT_BEFORE_KEY.string(val)
}

// TLSServerSubject returns an attribute KeyValue conforming to the
// "tls.server.subject" semantic conventions. It represents the distinguished
// name of subject of the x.509 certificate presented by the server.
export function tls_server_subject(val: string) -> attribute::KeyValue {
    return TLS_SERVER_SUBJECT_KEY.string(val)
}

// Enum values for tls.protocol.name
// ssl
// Stability: development
export let tls_protocol_name_ssl = TLS_PROTOCOL_NAME_KEY.string("ssl")
// tls
// Stability: development
export let tls_protocol_name_tls = TLS_PROTOCOL_NAME_KEY.string("tls")

// Namespace: url
// URLDomainKey is the attribute Key conforming to the "url.domain" semantic
// conventions. It represents the domain extracted from the `url.full`, such as
// "opentelemetry.io".
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "www.foo.bar", "opentelemetry.io", "3.12.167.2",
// "[1080:0:0:0:8:800:200C:417A]"
// Note: In some cases a URL may refer to an IP and/or port directly, without a
// domain name. In this case, the IP address would go to the domain field. If
// the URL contains a [literal IPv6 address] enclosed by `[` and `]`, the `[`
// and `]` characters should also be captured in the domain field.
//
// [literal IPv6 address]: https://www.rfc-editor.org/rfc/rfc2732#section-2
export const URL_DOMAIN_KEY = ("url.domain" as attribute::Key)
// URLExtensionKey is the attribute Key conforming to the "url.extension"
// semantic conventions. It represents the file extension extracted from the
// `url.full`, excluding the leading dot.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "png", "gz"
// Note: The file extension is only set if it exists, as not every url has a
// file extension. When the file name has multiple extensions `example.tar.gz`,
// only the last one should be captured `gz`, not `tar.gz`.
export const URL_EXTENSION_KEY = ("url.extension" as attribute::Key)
// URLFragmentKey is the attribute Key conforming to the "url.fragment" semantic
// conventions. It represents the [URI fragment] component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "SemConv"
//
// [URI fragment]: https://www.rfc-editor.org/rfc/rfc3986#section-3.5
export const URL_FRAGMENT_KEY = ("url.fragment" as attribute::Key)
// URLFullKey is the attribute Key conforming to the "url.full" semantic
// conventions. It represents the absolute URL describing a network resource
// according to [RFC3986].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "https://www.foo.bar/search?q=OpenTelemetry#SemConv", "//localhost"
// Note: For network calls, URL usually has
// `scheme://host[:port][path][?query][#fragment]` format, where the fragment
// is not transmitted over HTTP, but if it is known, it SHOULD be included
// nevertheless.
//
// `url.full` MUST NOT contain credentials passed via URL in form of
// `https://username:password@www.example.com/`.
// In such case username and password SHOULD be redacted and attribute's value
// SHOULD be `https://REDACTED:REDACTED@www.example.com/`.
//
// `url.full` SHOULD capture the absolute URL when it is available (or can be
// reconstructed).
//
// Sensitive content provided in `url.full` SHOULD be scrubbed when
// instrumentations can identify it.
//
//
// Query string values for the following keys SHOULD be redacted by default and
// replaced by the
// value `REDACTED`:
//
//   - [`AWSAccessKeyId`]
//   - [`Signature`]
//   - [`sig`]
//   - [`X-Goog-Signature`]
//
// This list is subject to change over time.
//
// When a query string value is redacted, the query string key SHOULD still be
// preserved, e.g.
// `https://www.example.com/path?color=blue&sig=REDACTED`.
//
// [RFC3986]: https://www.rfc-editor.org/rfc/rfc3986
// [`AWSAccessKeyId`]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/RESTAuthentication.html#RESTAuthenticationQueryStringAuth
// [`Signature`]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/RESTAuthentication.html#RESTAuthenticationQueryStringAuth
// [`sig`]: https://learn.microsoft.com/azure/storage/common/storage-sas-overview#sas-token
// [`X-Goog-Signature`]: https://cloud.google.com/storage/docs/access-control/signed-urls
export const URL_FULL_KEY = ("url.full" as attribute::Key)
// URLOriginalKey is the attribute Key conforming to the "url.original" semantic
// conventions. It represents the unmodified original URL as seen in the event
// source.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "https://www.foo.bar/search?q=OpenTelemetry#SemConv",
// "search?q=OpenTelemetry"
// Note: In network monitoring, the observed URL may be a full URL, whereas in
// access logs, the URL is often just represented as a path. This field is meant
// to represent the URL as it was observed, complete or not.
// `url.original` might contain credentials passed via URL in form of
// `https://username:password@www.example.com/`. In such case password and
// username SHOULD NOT be redacted and attribute's value SHOULD remain the same.
export const URL_ORIGINAL_KEY = ("url.original" as attribute::Key)
// URLPathKey is the attribute Key conforming to the "url.path" semantic
// conventions. It represents the [URI path] component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "/search"
// Note: Sensitive content provided in `url.path` SHOULD be scrubbed when
// instrumentations can identify it.
//
// [URI path]: https://www.rfc-editor.org/rfc/rfc3986#section-3.3
export const URL_PATH_KEY = ("url.path" as attribute::Key)
// URLPortKey is the attribute Key conforming to the "url.port" semantic
// conventions. It represents the port extracted from the `url.full`.
//
// Type: int
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: 443
export const URL_PORT_KEY = ("url.port" as attribute::Key)
// URLQueryKey is the attribute Key conforming to the "url.query" semantic
// conventions. It represents the [URI query] component.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "q=OpenTelemetry"
// Note: Sensitive content provided in `url.query` SHOULD be scrubbed when
// instrumentations can identify it.
//
//
// Query string values for the following keys SHOULD be redacted by default and
// replaced by the value `REDACTED`:
//
//   - [`AWSAccessKeyId`]
//   - [`Signature`]
//   - [`sig`]
//   - [`X-Goog-Signature`]
//
// This list is subject to change over time.
//
// When a query string value is redacted, the query string key SHOULD still be
// preserved, e.g.
// `q=OpenTelemetry&sig=REDACTED`.
//
// [URI query]: https://www.rfc-editor.org/rfc/rfc3986#section-3.4
// [`AWSAccessKeyId`]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/RESTAuthentication.html#RESTAuthenticationQueryStringAuth
// [`Signature`]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/RESTAuthentication.html#RESTAuthenticationQueryStringAuth
// [`sig`]: https://learn.microsoft.com/azure/storage/common/storage-sas-overview#sas-token
// [`X-Goog-Signature`]: https://cloud.google.com/storage/docs/access-control/signed-urls
export const URL_QUERY_KEY = ("url.query" as attribute::Key)
// URLRegisteredDomainKey is the attribute Key conforming to the
// "url.registered_domain" semantic conventions. It represents the highest
// registered url domain, stripped of the subdomain.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "example.com", "foo.co.uk"
// Note: This value can be determined precisely with the [public suffix list].
// For example, the registered domain for `foo.example.com` is `example.com`.
// Trying to approximate this by simply taking the last two labels will not work
// well for TLDs such as `co.uk`.
//
// [public suffix list]: https://publicsuffix.org/
export const URL_REGISTERED_DOMAIN_KEY = ("url.registered_domain" as attribute::Key)
// URLSchemeKey is the attribute Key conforming to the "url.scheme" semantic
// conventions. It represents the [URI scheme] component identifying the used
// protocol.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "https", "ftp", "telnet"
//
// [URI scheme]: https://www.rfc-editor.org/rfc/rfc3986#section-3.1
export const URL_SCHEME_KEY = ("url.scheme" as attribute::Key)
// URLSubdomainKey is the attribute Key conforming to the "url.subdomain"
// semantic conventions. It represents the subdomain portion of a fully
// qualified domain name includes all of the names except the host name under
// the registered_domain. In a partially qualified domain, or if the
// qualification level of the full name cannot be determined, subdomain contains
// all of the names below the registered domain.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "east", "sub2.sub1"
// Note: The subdomain portion of `www.east.mydomain.co.uk` is `east`. If the
// domain has multiple levels of subdomain, such as `sub2.sub1.example.com`, the
// subdomain field should contain `sub2.sub1`, with no trailing period.
export const URL_SUBDOMAIN_KEY = ("url.subdomain" as attribute::Key)
// URLTemplateKey is the attribute Key conforming to the "url.template" semantic
// conventions. It represents the low-cardinality template of an
// [absolute path reference].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "/users/{id}", "/users/:id", "/users?id={id}"
//
// [absolute path reference]: https://www.rfc-editor.org/rfc/rfc3986#section-4.2
export const URL_TEMPLATE_KEY = ("url.template" as attribute::Key)
// URLTopLevelDomainKey is the attribute Key conforming to the
// "url.top_level_domain" semantic conventions. It represents the effective top
// level domain (eTLD), also known as the domain suffix, is the last part of the
// domain name. For example, the top level domain for example.com is `com`.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "com", "co.uk"
// Note: This value can be determined precisely with the [public suffix list].
//
// [public suffix list]: https://publicsuffix.org/
export const URL_TOP_LEVEL_DOMAIN_KEY = ("url.top_level_domain" as attribute::Key)

// URLDomain returns an attribute KeyValue conforming to the "url.domain"
// semantic conventions. It represents the domain extracted from the `url.full`,
// such as "opentelemetry.io".
export function url_domain(val: string) -> attribute::KeyValue {
    return URL_DOMAIN_KEY.string(val)
}

// URLExtension returns an attribute KeyValue conforming to the "url.extension"
// semantic conventions. It represents the file extension extracted from the
// `url.full`, excluding the leading dot.
export function url_extension(val: string) -> attribute::KeyValue {
    return URL_EXTENSION_KEY.string(val)
}

// URLFragment returns an attribute KeyValue conforming to the "url.fragment"
// semantic conventions. It represents the [URI fragment] component.
//
// [URI fragment]: https://www.rfc-editor.org/rfc/rfc3986#section-3.5
export function url_fragment(val: string) -> attribute::KeyValue {
    return URL_FRAGMENT_KEY.string(val)
}

// URLFull returns an attribute KeyValue conforming to the "url.full" semantic
// conventions. It represents the absolute URL describing a network resource
// according to [RFC3986].
//
// [RFC3986]: https://www.rfc-editor.org/rfc/rfc3986
export function url_full(val: string) -> attribute::KeyValue {
    return URL_FULL_KEY.string(val)
}

// URLOriginal returns an attribute KeyValue conforming to the "url.original"
// semantic conventions. It represents the unmodified original URL as seen in the
// event source.
export function url_original(val: string) -> attribute::KeyValue {
    return URL_ORIGINAL_KEY.string(val)
}

// URLPath returns an attribute KeyValue conforming to the "url.path" semantic
// conventions. It represents the [URI path] component.
//
// [URI path]: https://www.rfc-editor.org/rfc/rfc3986#section-3.3
export function url_path(val: string) -> attribute::KeyValue {
    return URL_PATH_KEY.string(val)
}

// URLPort returns an attribute KeyValue conforming to the "url.port" semantic
// conventions. It represents the port extracted from the `url.full`.
export function url_port(val: integer) -> attribute::KeyValue {
    return URL_PORT_KEY.int(val)
}

// URLQuery returns an attribute KeyValue conforming to the "url.query" semantic
// conventions. It represents the [URI query] component.
//
// [URI query]: https://www.rfc-editor.org/rfc/rfc3986#section-3.4
export function url_query(val: string) -> attribute::KeyValue {
    return URL_QUERY_KEY.string(val)
}

// URLRegisteredDomain returns an attribute KeyValue conforming to the
// "url.registered_domain" semantic conventions. It represents the highest
// registered url domain, stripped of the subdomain.
export function url_registered_domain(val: string) -> attribute::KeyValue {
    return URL_REGISTERED_DOMAIN_KEY.string(val)
}

// URLScheme returns an attribute KeyValue conforming to the "url.scheme"
// semantic conventions. It represents the [URI scheme] component identifying the
// used protocol.
//
// [URI scheme]: https://www.rfc-editor.org/rfc/rfc3986#section-3.1
export function url_scheme(val: string) -> attribute::KeyValue {
    return URL_SCHEME_KEY.string(val)
}

// URLSubdomain returns an attribute KeyValue conforming to the "url.subdomain"
// semantic conventions. It represents the subdomain portion of a fully qualified
// domain name includes all of the names except the host name under the
// registered_domain. In a partially qualified domain, or if the qualification
// level of the full name cannot be determined, subdomain contains all of the
// names below the registered domain.
export function url_subdomain(val: string) -> attribute::KeyValue {
    return URL_SUBDOMAIN_KEY.string(val)
}

// URLTemplate returns an attribute KeyValue conforming to the "url.template"
// semantic conventions. It represents the low-cardinality template of an
// [absolute path reference].
//
// [absolute path reference]: https://www.rfc-editor.org/rfc/rfc3986#section-4.2
export function url_template(val: string) -> attribute::KeyValue {
    return URL_TEMPLATE_KEY.string(val)
}

// URLTopLevelDomain returns an attribute KeyValue conforming to the
// "url.top_level_domain" semantic conventions. It represents the effective top
// level domain (eTLD), also known as the domain suffix, is the last part of the
// domain name. For example, the top level domain for example.com is `com`.
export function url_top_level_domain(val: string) -> attribute::KeyValue {
    return URL_TOP_LEVEL_DOMAIN_KEY.string(val)
}

// Namespace: user
// UserEmailKey is the attribute Key conforming to the "user.email" semantic
// conventions. It represents the user email address.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "a.einstein@example.com"
export const USER_EMAIL_KEY = ("user.email" as attribute::Key)
// UserFullNameKey is the attribute Key conforming to the "user.full_name"
// semantic conventions. It represents the user's full name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Albert Einstein"
export const USER_FULL_NAME_KEY = ("user.full_name" as attribute::Key)
// UserHashKey is the attribute Key conforming to the "user.hash" semantic
// conventions. It represents the unique user hash to correlate information for
// a user in anonymized form.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "364fc68eaf4c8acec74a4e52d7d1feaa"
// Note: Useful if `user.id` or `user.name` contain confidential information and
// cannot be used.
export const USER_HASH_KEY = ("user.hash" as attribute::Key)
// UserIDKey is the attribute Key conforming to the "user.id" semantic
// conventions. It represents the unique identifier of the user.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "S-1-5-21-202424912787-2692429404-2351956786-1000"
export const USER_ID_KEY = ("user.id" as attribute::Key)
// UserNameKey is the attribute Key conforming to the "user.name" semantic
// conventions. It represents the short name or login/username of the user.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "a.einstein"
export const USER_NAME_KEY = ("user.name" as attribute::Key)
// UserRolesKey is the attribute Key conforming to the "user.roles" semantic
// conventions. It represents the array of user roles at the time of the event.
//
// Type: string[]
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "admin", "reporting_user"
export const USER_ROLES_KEY = ("user.roles" as attribute::Key)

// UserEmail returns an attribute KeyValue conforming to the "user.email"
// semantic conventions. It represents the user email address.
export function user_email(val: string) -> attribute::KeyValue {
    return USER_EMAIL_KEY.string(val)
}

// UserFullName returns an attribute KeyValue conforming to the "user.full_name"
// semantic conventions. It represents the user's full name.
export function user_full_name(val: string) -> attribute::KeyValue {
    return USER_FULL_NAME_KEY.string(val)
}

// UserHash returns an attribute KeyValue conforming to the "user.hash" semantic
// conventions. It represents the unique user hash to correlate information for a
// user in anonymized form.
export function user_hash(val: string) -> attribute::KeyValue {
    return USER_HASH_KEY.string(val)
}

// UserID returns an attribute KeyValue conforming to the "user.id" semantic
// conventions. It represents the unique identifier of the user.
export function user_id(val: string) -> attribute::KeyValue {
    return USER_ID_KEY.string(val)
}

// UserName returns an attribute KeyValue conforming to the "user.name" semantic
// conventions. It represents the short name or login/username of the user.
export function user_name(val: string) -> attribute::KeyValue {
    return USER_NAME_KEY.string(val)
}

// UserRoles returns an attribute KeyValue conforming to the "user.roles"
// semantic conventions. It represents the array of user roles at the time of the
// event.
export function user_roles(val: [string]...) -> attribute::KeyValue {
    return USER_ROLES_KEY.string_slice(val)
}

// Namespace: user_agent
// UserAgentNameKey is the attribute Key conforming to the "user_agent.name"
// semantic conventions. It represents the name of the user-agent extracted from
// original. Usually refers to the browser's name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Safari", "YourApp"
// Note: [Example] of extracting browser's name from original string. In the
// case of using a user-agent for non-browser products, such as microservices
// with multiple names/versions inside the `user_agent.original`, the most
// significant name SHOULD be selected. In such a scenario it should align with
// `user_agent.version`
//
// [Example]: https://www.whatsmyua.info
export const USER_AGENT_NAME_KEY = ("user_agent.name" as attribute::Key)
// UserAgentOriginalKey is the attribute Key conforming to the
// "user_agent.original" semantic conventions. It represents the value of the
// [HTTP User-Agent] header sent by the client.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Stable
//
// Examples: "CERN-LineMode/2.15 libwww/2.17b3", "Mozilla/5.0 (iPhone; CPU
// iPhone OS 14_7_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)
// Version/14.1.2 Mobile/15E148 Safari/604.1", "YourApp/1.0.0
// grpc-java-okhttp/1.27.2"
//
// [HTTP User-Agent]: https://www.rfc-editor.org/rfc/rfc9110.html#field.user-agent
export const USER_AGENT_ORIGINAL_KEY = ("user_agent.original" as attribute::Key)
// UserAgentOSNameKey is the attribute Key conforming to the
// "user_agent.os.name" semantic conventions. It represents the human readable
// operating system name.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "iOS", "Android", "Ubuntu"
// Note: For mapping user agent strings to OS names, libraries such as
// [ua-parser] can be utilized.
//
// [ua-parser]: https://github.com/ua-parser
export const USER_AGENT_OS_NAME_KEY = ("user_agent.os.name" as attribute::Key)
// UserAgentOSVersionKey is the attribute Key conforming to the
// "user_agent.os.version" semantic conventions. It represents the version
// string of the operating system as defined in [Version Attributes].
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "14.2.1", "18.04.1"
// Note: For mapping user agent strings to OS versions, libraries such as
// [ua-parser] can be utilized.
//
// [Version Attributes]: /docs/resource/README.md#version-attributes
// [ua-parser]: https://github.com/ua-parser
export const USER_AGENT_OS_VERSION_KEY = ("user_agent.os.version" as attribute::Key)
// UserAgentSyntheticTypeKey is the attribute Key conforming to the
// "user_agent.synthetic.type" semantic conventions. It represents the specifies
// the category of synthetic traffic, such as tests or bots.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// Note: This attribute MAY be derived from the contents of the
// `user_agent.original` attribute. Components that populate the attribute are
// responsible for determining what they consider to be synthetic bot or test
// traffic. This attribute can either be set for self-identification purposes,
// or on telemetry detected to be generated as a result of a synthetic request.
// This attribute is useful for distinguishing between genuine client traffic
// and synthetic traffic generated by bots or tests.
export const USER_AGENT_SYNTHETIC_TYPE_KEY = ("user_agent.synthetic.type" as attribute::Key)
// UserAgentVersionKey is the attribute Key conforming to the
// "user_agent.version" semantic conventions. It represents the version of the
// user-agent extracted from original. Usually refers to the browser's version.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "14.1.2", "1.0.0"
// Note: [Example] of extracting browser's version from original string. In the
// case of using a user-agent for non-browser products, such as microservices
// with multiple names/versions inside the `user_agent.original`, the most
// significant version SHOULD be selected. In such a scenario it should align
// with `user_agent.name`
//
// [Example]: https://www.whatsmyua.info
export const USER_AGENT_VERSION_KEY = ("user_agent.version" as attribute::Key)

// UserAgentName returns an attribute KeyValue conforming to the
// "user_agent.name" semantic conventions. It represents the name of the
// user-agent extracted from original. Usually refers to the browser's name.
export function user_agent_name(val: string) -> attribute::KeyValue {
    return USER_AGENT_NAME_KEY.string(val)
}

// UserAgentOriginal returns an attribute KeyValue conforming to the
// "user_agent.original" semantic conventions. It represents the value of the
// [HTTP User-Agent] header sent by the client.
//
// [HTTP User-Agent]: https://www.rfc-editor.org/rfc/rfc9110.html#field.user-agent
export function user_agent_original(val: string) -> attribute::KeyValue {
    return USER_AGENT_ORIGINAL_KEY.string(val)
}

// UserAgentOSName returns an attribute KeyValue conforming to the
// "user_agent.os.name" semantic conventions. It represents the human readable
// operating system name.
export function user_agent_os_name(val: string) -> attribute::KeyValue {
    return USER_AGENT_OS_NAME_KEY.string(val)
}

// UserAgentOSVersion returns an attribute KeyValue conforming to the
// "user_agent.os.version" semantic conventions. It represents the version string
// of the operating system as defined in [Version Attributes].
//
// [Version Attributes]: /docs/resource/README.md#version-attributes
export function user_agent_os_version(val: string) -> attribute::KeyValue {
    return USER_AGENT_OS_VERSION_KEY.string(val)
}

// UserAgentVersion returns an attribute KeyValue conforming to the
// "user_agent.version" semantic conventions. It represents the version of the
// user-agent extracted from original. Usually refers to the browser's version.
export function user_agent_version(val: string) -> attribute::KeyValue {
    return USER_AGENT_VERSION_KEY.string(val)
}

// Enum values for user_agent.synthetic.type
// Bot source.
// Stability: development
export let user_agent_synthetic_type_bot = USER_AGENT_SYNTHETIC_TYPE_KEY.string("bot")
// Synthetic test source.
// Stability: development
export let user_agent_synthetic_type_test = USER_AGENT_SYNTHETIC_TYPE_KEY.string("test")

// Namespace: vcs
// VCSChangeIDKey is the attribute Key conforming to the "vcs.change.id"
// semantic conventions. It represents the ID of the change (pull request/merge
// request/changelist) if applicable. This is usually a unique (within
// repository) identifier generated by the VCS system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "123"
export const VCS_CHANGE_ID_KEY = ("vcs.change.id" as attribute::Key)
// VCSChangeStateKey is the attribute Key conforming to the "vcs.change.state"
// semantic conventions. It represents the state of the change (pull
// request/merge request/changelist).
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "open", "closed", "merged"
export const VCS_CHANGE_STATE_KEY = ("vcs.change.state" as attribute::Key)
// VCSChangeTitleKey is the attribute Key conforming to the "vcs.change.title"
// semantic conventions. It represents the human readable title of the change
// (pull request/merge request/changelist). This title is often a brief summary
// of the change and may get merged in to a ref as the commit summary.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "Fixes broken thing", "feat: add my new feature", "[chore] update
// dependency"
export const VCS_CHANGE_TITLE_KEY = ("vcs.change.title" as attribute::Key)
// VCSLineChangeTypeKey is the attribute Key conforming to the
// "vcs.line_change.type" semantic conventions. It represents the type of line
// change being measured on a branch or change.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "added", "removed"
export const VCS_LINE_CHANGE_TYPE_KEY = ("vcs.line_change.type" as attribute::Key)
// VCSOwnerNameKey is the attribute Key conforming to the "vcs.owner.name"
// semantic conventions. It represents the group owner within the version
// control system.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-org", "myteam", "business-unit"
export const VCS_OWNER_NAME_KEY = ("vcs.owner.name" as attribute::Key)
// VCSProviderNameKey is the attribute Key conforming to the "vcs.provider.name"
// semantic conventions. It represents the name of the version control system
// provider.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "github", "gitlab", "gitea", "bitbucket"
export const VCS_PROVIDER_NAME_KEY = ("vcs.provider.name" as attribute::Key)
// VCSRefBaseNameKey is the attribute Key conforming to the "vcs.ref.base.name"
// semantic conventions. It represents the name of the [reference] such as
// **branch** or **tag** in the repository.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-feature-branch", "tag-1-test"
// Note: `base` refers to the starting point of a change. For example, `main`
// would be the base reference of type branch if you've created a new
// reference of type branch from it and created new commits.
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export const VCS_REF_BASE_NAME_KEY = ("vcs.ref.base.name" as attribute::Key)
// VCSRefBaseRevisionKey is the attribute Key conforming to the
// "vcs.ref.base.revision" semantic conventions. It represents the revision,
// literally [revised version], The revision most often refers to a commit
// object in Git, or a revision number in SVN.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "9d59409acf479dfa0df1aa568182e43e43df8bbe28d60fcf2bc52e30068802cc",
// "main", "123", "HEAD"
// Note: `base` refers to the starting point of a change. For example, `main`
// would be the base reference of type branch if you've created a new
// reference of type branch from it and created new commits. The
// revision can be a full [hash value (see
// glossary)],
// of the recorded change to a ref within a repository pointing to a
// commit [commit] object. It does
// not necessarily have to be a hash; it can simply define a [revision
// number]
// which is an integer that is monotonically increasing. In cases where
// it is identical to the `ref.base.name`, it SHOULD still be included.
// It is up to the implementer to decide which value to set as the
// revision based on the VCS system and situational context.
//
// [revised version]: https://www.merriam-webster.com/dictionary/revision
// [hash value (see
// glossary)]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf
// [commit]: https://git-scm.com/docs/git-commit
// [revision
// number]: https://svnbook.red-bean.com/en/1.7/svn.tour.revs.specifiers.html
export const VCS_REF_BASE_REVISION_KEY = ("vcs.ref.base.revision" as attribute::Key)
// VCSRefBaseTypeKey is the attribute Key conforming to the "vcs.ref.base.type"
// semantic conventions. It represents the type of the [reference] in the
// repository.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "branch", "tag"
// Note: `base` refers to the starting point of a change. For example, `main`
// would be the base reference of type branch if you've created a new
// reference of type branch from it and created new commits.
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export const VCS_REF_BASE_TYPE_KEY = ("vcs.ref.base.type" as attribute::Key)
// VCSRefHeadNameKey is the attribute Key conforming to the "vcs.ref.head.name"
// semantic conventions. It represents the name of the [reference] such as
// **branch** or **tag** in the repository.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "my-feature-branch", "tag-1-test"
// Note: `head` refers to where you are right now; the current reference at a
// given time.
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export const VCS_REF_HEAD_NAME_KEY = ("vcs.ref.head.name" as attribute::Key)
// VCSRefHeadRevisionKey is the attribute Key conforming to the
// "vcs.ref.head.revision" semantic conventions. It represents the revision,
// literally [revised version], The revision most often refers to a commit
// object in Git, or a revision number in SVN.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "9d59409acf479dfa0df1aa568182e43e43df8bbe28d60fcf2bc52e30068802cc",
// "main", "123", "HEAD"
// Note: `head` refers to where you are right now; the current reference at a
// given time.The revision can be a full [hash value (see
// glossary)],
// of the recorded change to a ref within a repository pointing to a
// commit [commit] object. It does
// not necessarily have to be a hash; it can simply define a [revision
// number]
// which is an integer that is monotonically increasing. In cases where
// it is identical to the `ref.head.name`, it SHOULD still be included.
// It is up to the implementer to decide which value to set as the
// revision based on the VCS system and situational context.
//
// [revised version]: https://www.merriam-webster.com/dictionary/revision
// [hash value (see
// glossary)]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf
// [commit]: https://git-scm.com/docs/git-commit
// [revision
// number]: https://svnbook.red-bean.com/en/1.7/svn.tour.revs.specifiers.html
export const VCS_REF_HEAD_REVISION_KEY = ("vcs.ref.head.revision" as attribute::Key)
// VCSRefHeadTypeKey is the attribute Key conforming to the "vcs.ref.head.type"
// semantic conventions. It represents the type of the [reference] in the
// repository.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "branch", "tag"
// Note: `head` refers to where you are right now; the current reference at a
// given time.
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export const VCS_REF_HEAD_TYPE_KEY = ("vcs.ref.head.type" as attribute::Key)
// VCSRefTypeKey is the attribute Key conforming to the "vcs.ref.type" semantic
// conventions. It represents the type of the [reference] in the repository.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "branch", "tag"
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export const VCS_REF_TYPE_KEY = ("vcs.ref.type" as attribute::Key)
// VCSRepositoryNameKey is the attribute Key conforming to the
// "vcs.repository.name" semantic conventions. It represents the human readable
// name of the repository. It SHOULD NOT include any additional identifier like
// Group/SubGroup in GitLab or organization in GitHub.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "semantic-conventions", "my-cool-repo"
// Note: Due to it only being the name, it can clash with forks of the same
// repository if collecting telemetry across multiple orgs or groups in
// the same backends.
export const VCS_REPOSITORY_NAME_KEY = ("vcs.repository.name" as attribute::Key)
// VCSRepositoryURLFullKey is the attribute Key conforming to the
// "vcs.repository.url.full" semantic conventions. It represents the
// [canonical URL] of the repository providing the complete HTTP(S) address in
// order to locate and identify the repository through a browser.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples:
// "https://github.com/opentelemetry/open-telemetry-collector-contrib",
// "https://gitlab.com/my-org/my-project/my-projects-project/repo"
// Note: In Git Version Control Systems, the canonical URL SHOULD NOT include
// the `.git` extension.
//
// [canonical URL]: https://support.google.com/webmasters/answer/10347851?hl=en#:~:text=A%20canonical%20URL%20is%20the,Google%20chooses%20one%20as%20canonical.
export const VCS_REPOSITORY_URL_FULL_KEY = ("vcs.repository.url.full" as attribute::Key)
// VCSRevisionDeltaDirectionKey is the attribute Key conforming to the
// "vcs.revision_delta.direction" semantic conventions. It represents the type
// of revision comparison.
//
// Type: Enum
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "ahead", "behind"
export const VCS_REVISION_DELTA_DIRECTION_KEY = ("vcs.revision_delta.direction" as attribute::Key)

// VCSChangeID returns an attribute KeyValue conforming to the "vcs.change.id"
// semantic conventions. It represents the ID of the change (pull request/merge
// request/changelist) if applicable. This is usually a unique (within
// repository) identifier generated by the VCS system.
export function vcs_change_id(val: string) -> attribute::KeyValue {
    return VCS_CHANGE_ID_KEY.string(val)
}

// VCSChangeTitle returns an attribute KeyValue conforming to the
// "vcs.change.title" semantic conventions. It represents the human readable
// title of the change (pull request/merge request/changelist). This title is
// often a brief summary of the change and may get merged in to a ref as the
// commit summary.
export function vcs_change_title(val: string) -> attribute::KeyValue {
    return VCS_CHANGE_TITLE_KEY.string(val)
}

// VCSOwnerName returns an attribute KeyValue conforming to the "vcs.owner.name"
// semantic conventions. It represents the group owner within the version control
// system.
export function vcs_owner_name(val: string) -> attribute::KeyValue {
    return VCS_OWNER_NAME_KEY.string(val)
}

// VCSRefBaseName returns an attribute KeyValue conforming to the
// "vcs.ref.base.name" semantic conventions. It represents the name of the
// [reference] such as **branch** or **tag** in the repository.
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export function vcs_ref_base_name(val: string) -> attribute::KeyValue {
    return VCS_REF_BASE_NAME_KEY.string(val)
}

// VCSRefBaseRevision returns an attribute KeyValue conforming to the
// "vcs.ref.base.revision" semantic conventions. It represents the revision,
// literally [revised version], The revision most often refers to a commit object
// in Git, or a revision number in SVN.
//
// [revised version]: https://www.merriam-webster.com/dictionary/revision
export function vcs_ref_base_revision(val: string) -> attribute::KeyValue {
    return VCS_REF_BASE_REVISION_KEY.string(val)
}

// VCSRefHeadName returns an attribute KeyValue conforming to the
// "vcs.ref.head.name" semantic conventions. It represents the name of the
// [reference] such as **branch** or **tag** in the repository.
//
// [reference]: https://git-scm.com/docs/gitglossary#def_ref
export function vcs_ref_head_name(val: string) -> attribute::KeyValue {
    return VCS_REF_HEAD_NAME_KEY.string(val)
}

// VCSRefHeadRevision returns an attribute KeyValue conforming to the
// "vcs.ref.head.revision" semantic conventions. It represents the revision,
// literally [revised version], The revision most often refers to a commit object
// in Git, or a revision number in SVN.
//
// [revised version]: https://www.merriam-webster.com/dictionary/revision
export function vcs_ref_head_revision(val: string) -> attribute::KeyValue {
    return VCS_REF_HEAD_REVISION_KEY.string(val)
}

// VCSRepositoryName returns an attribute KeyValue conforming to the
// "vcs.repository.name" semantic conventions. It represents the human readable
// name of the repository. It SHOULD NOT include any additional identifier like
// Group/SubGroup in GitLab or organization in GitHub.
export function vcs_repository_name(val: string) -> attribute::KeyValue {
    return VCS_REPOSITORY_NAME_KEY.string(val)
}

// VCSRepositoryURLFull returns an attribute KeyValue conforming to the
// "vcs.repository.url.full" semantic conventions. It represents the
// [canonical URL] of the repository providing the complete HTTP(S) address in
// order to locate and identify the repository through a browser.
//
// [canonical URL]: https://support.google.com/webmasters/answer/10347851?hl=en#:~:text=A%20canonical%20URL%20is%20the,Google%20chooses%20one%20as%20canonical.
export function vcs_repository_url_full(val: string) -> attribute::KeyValue {
    return VCS_REPOSITORY_URL_FULL_KEY.string(val)
}

// Enum values for vcs.change.state
// Open means the change is currently active and under review. It hasn't been
// merged into the target branch yet, and it's still possible to make changes or
// add comments.
// Stability: development
export let vcs_change_state_open = VCS_CHANGE_STATE_KEY.string("open")
// WIP (work-in-progress, draft) means the change is still in progress and not
// yet ready for a full review. It might still undergo significant changes.
// Stability: development
export let vcs_change_state_wip = VCS_CHANGE_STATE_KEY.string("wip")
// Closed means the merge request has been closed without merging. This can
// happen for various reasons, such as the changes being deemed unnecessary, the
// issue being resolved in another way, or the author deciding to withdraw the
// request.
// Stability: development
export let vcs_change_state_closed = VCS_CHANGE_STATE_KEY.string("closed")
// Merged indicates that the change has been successfully integrated into the
// target codebase.
// Stability: development
export let vcs_change_state_merged = VCS_CHANGE_STATE_KEY.string("merged")

// Enum values for vcs.line_change.type
// How many lines were added.
// Stability: development
export let vcs_line_change_type_added = VCS_LINE_CHANGE_TYPE_KEY.string("added")
// How many lines were removed.
// Stability: development
export let vcs_line_change_type_removed = VCS_LINE_CHANGE_TYPE_KEY.string("removed")

// Enum values for vcs.provider.name
// [GitHub]
// Stability: development
//
// [GitHub]: https://github.com
export let vcs_provider_name_github = VCS_PROVIDER_NAME_KEY.string("github")
// [GitLab]
// Stability: development
//
// [GitLab]: https://gitlab.com
export let vcs_provider_name_gitlab = VCS_PROVIDER_NAME_KEY.string("gitlab")
// [Gitea]
// Stability: development
//
// [Gitea]: https://gitea.io
export let vcs_provider_name_gitea = VCS_PROVIDER_NAME_KEY.string("gitea")
// [Bitbucket]
// Stability: development
//
// [Bitbucket]: https://bitbucket.org
export let vcs_provider_name_bitbucket = VCS_PROVIDER_NAME_KEY.string("bitbucket")

// Enum values for vcs.ref.base.type
// [branch]
// Stability: development
//
// [branch]: https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-aiddefbranchabranch
export let vcs_ref_base_type_branch = VCS_REF_BASE_TYPE_KEY.string("branch")
// [tag]
// Stability: development
//
// [tag]: https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-aiddeftagatag
export let vcs_ref_base_type_tag = VCS_REF_BASE_TYPE_KEY.string("tag")

// Enum values for vcs.ref.head.type
// [branch]
// Stability: development
//
// [branch]: https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-aiddefbranchabranch
export let vcs_ref_head_type_branch = VCS_REF_HEAD_TYPE_KEY.string("branch")
// [tag]
// Stability: development
//
// [tag]: https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-aiddeftagatag
export let vcs_ref_head_type_tag = VCS_REF_HEAD_TYPE_KEY.string("tag")

// Enum values for vcs.ref.type
// [branch]
// Stability: development
//
// [branch]: https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-aiddefbranchabranch
export let vcs_ref_type_branch = VCS_REF_TYPE_KEY.string("branch")
// [tag]
// Stability: development
//
// [tag]: https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-aiddeftagatag
export let vcs_ref_type_tag = VCS_REF_TYPE_KEY.string("tag")

// Enum values for vcs.revision_delta.direction
// How many revisions the change is behind the target ref.
// Stability: development
export let vcs_revision_delta_direction_behind = VCS_REVISION_DELTA_DIRECTION_KEY.string("behind")
// How many revisions the change is ahead of the target ref.
// Stability: development
export let vcs_revision_delta_direction_ahead = VCS_REVISION_DELTA_DIRECTION_KEY.string("ahead")

// Namespace: webengine
// WebEngineDescriptionKey is the attribute Key conforming to the
// "webengine.description" semantic conventions. It represents the additional
// description of the web engine (e.g. detailed version and edition
// information).
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "WildFly Full 21.0.0.Final (WildFly Core 13.0.1.Final) -
// 2.2.2.Final"
export const WEB_ENGINE_DESCRIPTION_KEY = ("webengine.description" as attribute::Key)
// WebEngineNameKey is the attribute Key conforming to the "webengine.name"
// semantic conventions. It represents the name of the web engine.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "WildFly"
export const WEB_ENGINE_NAME_KEY = ("webengine.name" as attribute::Key)
// WebEngineVersionKey is the attribute Key conforming to the
// "webengine.version" semantic conventions. It represents the version of the
// web engine.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "21.0.0"
export const WEB_ENGINE_VERSION_KEY = ("webengine.version" as attribute::Key)

// WebEngineDescription returns an attribute KeyValue conforming to the
// "webengine.description" semantic conventions. It represents the additional
// description of the web engine (e.g. detailed version and edition information).
export function web_engine_description(val: string) -> attribute::KeyValue {
    return WEB_ENGINE_DESCRIPTION_KEY.string(val)
}

// WebEngineName returns an attribute KeyValue conforming to the "webengine.name"
// semantic conventions. It represents the name of the web engine.
export function web_engine_name(val: string) -> attribute::KeyValue {
    return WEB_ENGINE_NAME_KEY.string(val)
}

// WebEngineVersion returns an attribute KeyValue conforming to the
// "webengine.version" semantic conventions. It represents the version of the web
// engine.
export function web_engine_version(val: string) -> attribute::KeyValue {
    return WEB_ENGINE_VERSION_KEY.string(val)
}

// Namespace: zos
// ZOSSmfIDKey is the attribute Key conforming to the "zos.smf.id" semantic
// conventions. It represents the System Management Facility (SMF) Identifier
// uniquely identified a z/OS system within a SYSPLEX or mainframe environment
// and is used for system and performance analysis.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "SYS1"
export const ZOS_SMF_ID_KEY = ("zos.smf.id" as attribute::Key)
// ZOSSysplexNameKey is the attribute Key conforming to the "zos.sysplex.name"
// semantic conventions. It represents the name of the SYSPLEX to which the z/OS
// system belongs too.
//
// Type: string
// RequirementLevel: Recommended
// Stability: Development
//
// Examples: "SYSPLEX1"
export const ZOS_SYSPLEX_NAME_KEY = ("zos.sysplex.name" as attribute::Key)

// ZOSSmfID returns an attribute KeyValue conforming to the "zos.smf.id" semantic
// conventions. It represents the System Management Facility (SMF) Identifier
// uniquely identified a z/OS system within a SYSPLEX or mainframe environment
// and is used for system and performance analysis.
export function zos_smf_id(val: string) -> attribute::KeyValue {
    return ZOS_SMF_ID_KEY.string(val)
}

// ZOSSysplexName returns an attribute KeyValue conforming to the
// "zos.sysplex.name" semantic conventions. It represents the name of the SYSPLEX
// to which the z/OS system belongs too.
export function zos_sysplex_name(val: string) -> attribute::KeyValue {
    return ZOS_SYSPLEX_NAME_KEY.string(val)
}
